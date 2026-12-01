module rules

import document
import tagger

// Imperatives is STE rule 5.3 (in part): write instructions in the imperative
// (command) form. In a procedure, it reports "you must", "you should", "you
// have to" and "you need to" before a verb: "Before you remove the clamp, you
// must disconnect the hose" is "disconnect the hose".
//
// "must" is permitted in a safety instruction ("WARNING:") and in a condition
// ("If you must cut the wire"), so these aren't reported. The passive voice
// ("The test can be continued") is reported by rule 3.4.
pub struct Imperatives {}

pub fn (r Imperatives) id() string {
	return '5.3'
}

pub fn (r Imperatives) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for paragraph in doc.paragraphs {
		if paragraph_mode(paragraph, opts) != .procedure || is_safety_instruction(paragraph) {
			continue
		}
		for tags in tagged_steps(paragraph, opts) {
			for i, t in tags {
				if t.word != 'you' || is_word(tags, previous(tags, i), 'if')
					|| in_condition(tags, i) {
					continue
				}
				modal := skip_adverbs(tags, i + 1)
				j := skip_modal(tags, modal)
				if j == modal {
					continue
				}
				has_not := j < tags.len && tags[j].word == 'not'
				verb := skip_adverbs(tags, j)
				if verb == tags.len || tags[verb].pos != .verb || !tags[verb].is_base {
					continue
				}

				text := span(tags, i, verb)
				mut command := tags[verb].word
				if has_not {
					command = 'do not ${command}'
				}
				command = match_case(command, t.token.text)
				message := '"${text}" is not the imperative form (write "${command}")'
				problems << warning(r.id(), t, message)
			}
		}
	}
	return problems
}

// in_condition is true if tags[i] is in a condition at the start of the step
// ("If you must cut the wire, ..."), which ends at a comma.
fn in_condition(tags []tagger.Tag, i int) bool {
	start := if tags.len > 1 && tags[1].token.text == ':' { 2 } else { 0 }
	return start < i && tags[start].word in condition_words
		&& !tags[start..i].any(it.token.text == ',')
}
