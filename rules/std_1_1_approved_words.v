module rules

import dictionary
import document

// ApprovedWords is STE rule 1.1, for the words that vernacular's dictionary
// knows are not approved. It suggests their approved alternatives.
//
// Words that aren't in the dictionary aren't reported, since they can be
// technical nouns or technical verbs, which STE permits (rules 1.5 and 1.12).
// Quoted text isn't checked, since it can't be changed.
pub struct ApprovedWords {}

pub fn (r ApprovedWords) id() string {
	return '1.1'
}

pub fn (r ApprovedWords) check(doc document.Document, opts Options) []Problem {
	tokens := doc.unquoted_tokens()
	mut problems := []Problem{}
	mut i := 0
	outer: for i < tokens.len {
		// The longest phrase first, so that "in order to" is found before "in".
		mut n := dictionary.longest_phrase
		if n > tokens.len - i {
			n = tokens.len - i
		}
		for ; n > 0; n-- {
			words := tokens[i..i + n]
			form := words.map(it.text.to_lower().replace('’', "'")).join(' ')
			if entry := dictionary.not_approved_form(form) {
				text := words.map(it.text).join(' ')
				choices := quote_choices(entry.alternatives, text)
				problems << Problem{
					rule:    r.id()
					line:    words[0].line
					col:     words[0].col
					message: '"${text}" is not approved (use ${choices})'
				}
				i += n
				continue outer
			}
		}
		i++
	}
	return problems
}
