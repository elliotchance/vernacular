module rules

import document
import tagger

// Conditions is STE rule 5.4: when the reader must know about a condition
// first, start the instruction with it, and put a comma after it. In a
// procedure, it reports:
//
// - A condition after the instruction: "Set the switch to NORMAL when the
//   light comes on" is "When the light comes on, set the switch to NORMAL".
//   Only conditions with "if" and "when" are found, since "until" and "before"
//   usually give the end or the order of the work. A condition in a clause
//   ("Make sure that it stops when ...") or in parentheses isn't reported.
// - A condition first, without a comma before the instruction: "When the
//   light comes on set the switch to NORMAL".
//
// A safety instruction ("WARNING:") is checked too.
pub struct Conditions {}

// Words that start a condition at the start of an instruction.
const leading_conditions = ['if', 'when', 'before', 'after', 'until', 'while']

pub fn (r Conditions) id() string {
	return '5.4'
}

pub fn (r Conditions) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for paragraph in doc.paragraphs {
		if paragraph_mode(paragraph, opts) != .procedure {
			continue
		}
		for tags in tagged_steps(paragraph, opts) {
			start := label_end(tags)
			if start < tags.len && tags[start].word in leading_conditions {
				r.check_comma(mut problems, tags, start)
			} else if instruction_start(tags) == start {
				r.check_condition_after(mut problems, tags, start)
			}
		}
	}
	return problems
}

// check_comma reports a condition at the start of a step that doesn't end
// with a comma before the instruction.
fn (r Conditions) check_comma(mut problems []Problem, tags []tagger.Tag, start int) {
	if tags.any(it.token.text == ',') {
		return
	}
	verb := verb_after_condition(tags, start)
	if verb >= 0 {
		message := 'put a comma after the condition, before "${tags[verb].token.text}"'
		problems << warning(r.id(), tags[verb], message)
	}
}

// check_condition_after reports "if" or "when" after the instruction. Text in
// parentheses is a sentence of its own (rule 8.5), so it isn't checked.
fn (r Conditions) check_condition_after(mut problems []Problem, tags []tagger.Tag, start int) {
	mut depth := 0
	for k in start + 1 .. tags.len {
		t := tags[k]
		if t.token.text == '(' {
			depth++
		} else if t.token.text == ')' {
			depth--
		}
		if depth > 0 {
			continue
		}
		if t.word in ['that', 'which', 'who'] {
			return
		}
		if t.word !in ['if', 'when'] {
			continue
		}
		mut end := tags.len
		for end > k && tags[end - 1].pos == .punctuation {
			end--
		}
		condition := capitalize_first(joined(tags[k..end]))
		verb := lower_first(tags[start].token.text)
		message := 'put the condition first, with a comma after it ("${condition}, ${verb} ...")'
		problems << warning(r.id(), t, message)
		return
	}
}

// label_end is the index after a label ("NOTE:", "WARNING:") at the start of
// a step, or 0.
fn label_end(tags []tagger.Tag) int {
	return if tags.len > 1 && tags[1].token.text == ':' { 2 } else { 0 }
}

// joined is the text of tags, with no space before punctuation such as ","
// and ")", or after "(".
fn joined(tags []tagger.Tag) string {
	mut s := ''
	for i, t in tags {
		text := t.token.text
		no_space := text in [',', '.', ';', ':', ')', ']', '”', '!', '?']
			|| (i > 0 && tags[i - 1].token.text in ['(', '[', '“'])
		if i > 0 && !no_space {
			s += ' '
		}
		s += text
	}
	return s
}

fn capitalize_first(s string) string {
	if s.len == 0 {
		return s
	}
	return s[..1].to_upper() + s[1..]
}

// lower_first is "set" for "Set", but "NASA" stays "NASA".
fn lower_first(s string) string {
	if s.len < 2 || s.to_upper() == s {
		return s
	}
	return s[..1].to_lower() + s[1..]
}
