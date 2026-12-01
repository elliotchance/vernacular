module rules

import document

// Notes is STE rule 5.5: write notes only to give information, not
// instructions. In a note ("NOTE: ..."), it reports a sentence that starts with
// a verb in the imperative form, and "must", which gives a requirement.
//
// Notes are descriptive, so their sentences can have 25 words (rule 6.3)
// instead of 20.
pub struct Notes {}

pub fn (r Notes) id() string {
	return '5.5'
}

pub fn (r Notes) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for paragraph in doc.paragraphs {
		if !is_note(paragraph) {
			continue
		}
		for tags in tagged_steps(paragraph, opts) {
			start := instruction_start(tags)
			if start >= 0 {
				verb := tags[start].token.text
				message := 'a note must not give an instruction ("${verb}") (write it as a step, a warning or a caution)'
				problems << warning(r.id(), tags[start], message)
			}
			for t in tags {
				if t.word == 'must' {
					message := 'a note must not give a requirement ("${t.token.text}") (write it as a step, a warning or a caution)'
					problems << warning(r.id(), t, message)
				}
			}
		}
	}
	return problems
}
