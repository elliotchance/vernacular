module rules

import document
import tagger

// Procedures are instructions: each step starts with a verb in the imperative
// (command) form, maybe after a condition: "Remove the cover.", "When the
// light comes on, set the switch to OFF." Descriptions give information.
//
// A note ("NOTE: ...") is always descriptive (rule 5.5). A safety instruction
// ("WARNING:", "CAUTION:" or "DANGER:") can use "must" (rule 5.3).

// The labels of a safety instruction (rule 7.1).
const safety_labels = ['warning', 'caution', 'danger']

// Words that start a condition before an instruction (rule 5.4).
const condition_words = ['if', 'when', 'before', 'after', 'until', 'while', 'as', 'during', 'to']

// paragraph_mode is the mode of a paragraph. With Mode.auto, it's a procedure
// if at least half of its steps are instructions. A sentence that introduces
// a vertical list is one step with its items.
fn paragraph_mode(p document.Paragraph, opts Options) Mode {
	if is_note(p) {
		return .description
	}
	if opts.mode != .auto {
		return opts.mode
	}
	all_steps := main_steps(p)
	instructions := all_steps.filter(instruction_start(tagger.tag(it, opts.words)) >= 0)
	if all_steps.len > 0 && instructions.len * 2 >= all_steps.len {
		return .procedure
	}
	return .description
}

// steps is the unquoted tokens of each sentence and list item in the
// paragraph.
fn steps(p document.Paragraph) [][]document.Token {
	mut result := [][]document.Token{}
	for sentence in p.sentences {
		add_steps(mut result, sentence)
	}
	return result
}

fn add_steps(mut result [][]document.Token, s document.Sentence) {
	tokens := s.unquoted()
	if tokens.len > 0 {
		result << tokens
	}
	for item in s.items {
		add_steps(mut result, item)
	}
}

// main_steps is like steps, but a sentence that introduces a vertical list is
// one step with its items ("Make sure that you have:").
fn main_steps(p document.Paragraph) [][]document.Token {
	mut result := [][]document.Token{}
	for sentence in p.sentences {
		add_main_steps(mut result, sentence)
	}
	return result
}

fn add_main_steps(mut result [][]document.Token, s document.Sentence) {
	tokens := s.unquoted()
	if tokens.len > 0 {
		result << tokens
		return
	}
	for item in s.items {
		add_main_steps(mut result, item)
	}
}

// tagged_steps is steps, tagged.
fn tagged_steps(p document.Paragraph, opts Options) [][]tagger.Tag {
	return steps(p).map(tagger.tag(it, opts.words))
}

// label is the label that the paragraph starts with, in lowercase: "note" for
// "NOTE:" or "Note:", or "".
fn label(p document.Paragraph) string {
	if p.sentences.len == 0 || p.sentences[0].tokens.len < 2 {
		return ''
	}
	tokens := p.sentences[0].tokens
	if tokens[1].text != ':' {
		return ''
	}
	return tokens[0].text.to_lower()
}

fn is_note(p document.Paragraph) bool {
	return label(p) in ['note', 'notes']
}

fn is_safety_instruction(p document.Paragraph) bool {
	return label(p) in safety_labels
}

// instruction_start is the index of the verb in the imperative form that the
// step starts with, after a label ("NOTE:"), a condition ("If it is dry,")
// and adverbs ("Then", "Carefully"). It's -1 if the step isn't an
// instruction.
fn instruction_start(tags []tagger.Tag) int {
	mut i := 0
	if tags.len > 1 && tags[1].token.text == ':' {
		i = 2
	}
	if i < tags.len && tags[i].word in condition_words {
		condition := i
		for i < tags.len && tags[i].token.text != ',' {
			i++
		}
		if i == tags.len {
			// No comma, which rule 5.4 reports.
			return verb_after_condition(tags, condition)
		}
	}
	for i < tags.len && (tags[i].pos in [.adverb, .punctuation] || tags[i].word == 'then') {
		i++
	}
	if i < tags.len && tags[i].pos == .verb && tags[i].is_base {
		return i
	}
	// "Don't touch", which rule 4.2 reports.
	if i < tags.len && tags[i].word == "don't" {
		return i
	}
	// "You must disconnect", which rule 5.3 reports.
	if i < tags.len && tags[i].word == 'you' {
		mut j := skip_modal(tags, skip_adverbs(tags, i + 1))
		if j > i + 1 {
			j = skip_adverbs(tags, j)
			if j < tags.len && tags[j].pos == .verb && tags[j].is_base {
				return j
			}
		}
	}
	return -1
}

// verb_after_condition is the index of the verb in the imperative form after a
// condition at i that has no comma ("When the light comes on set the switch"),
// or -1. A verb after a pronoun, an article, a modal verb or "to" is in the
// condition ("If you must cut the wire").
fn verb_after_condition(tags []tagger.Tag, i int) int {
	for k in i + 2 .. tags.len {
		t := tags[k]
		before := tags[k - 1]
		if t.pos == .verb && t.is_base && before.pos !in [.pronoun, .determiner]
			&& before.aux != .modal && before.word != 'to' {
			return k
		}
	}
	return -1
}

// skip_modal is the index after "must", "should", "have to" or "need to" at i,
// or i.
fn skip_modal(tags []tagger.Tag, i int) int {
	if is_word(tags, i, 'must') || is_word(tags, i, 'should') {
		return i + 1
	}
	if (is_word(tags, i, 'have') || is_word(tags, i, 'need')) && is_word(tags, i + 1, 'to') {
		return i + 2
	}
	return i
}
