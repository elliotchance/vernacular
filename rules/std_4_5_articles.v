module rules

import document

// Articles is STE rule 4.5 (in part): use "the" correctly. It reports "the"
// before a noun that has an alphanumeric identifier, which makes it a proper
// noun: "Tag the circuit breaker 36L7" is "Tag circuit breaker 36L7".
//
// The rest of the rule (use an article before a noun, except in general
// statements) can't be told apart from correct text such as "Remove oil and
// grease", so it isn't checked.
pub struct Articles {}

pub fn (r Articles) id() string {
	return '4.5'
}

pub fn (r Articles) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for tags in tagged_sentences(doc, opts) {
		for i, t in tags {
			if t.word != 'the' {
				continue
			}
			end := cluster_end(tags, i + 1)
			if end > i + 1 && end < tags.len && is_identifier(tags[end].token.text) {
				text := span(tags, i + 1, end)
				message := 'do not use "${t.token.text}" before a noun with an identifier (write "${text}")'
				problems << warning(r.id(), t, message)
			}
		}
	}
	return problems
}

// is_identifier is true for "36L7" and "CB12", which have letters and digits.
fn is_identifier(text string) bool {
	runes := text.runes()
	return runes.any(it >= `0` && it <= `9`)
		&& runes.any(it.str().to_upper() != it.str().to_lower()) && !document.is_unit(text)
}
