module rules

import dictionary
import document

// AmericanSpelling is STE rule 1.14: use American English spelling. Quoted
// text isn't checked, since the rule says to keep it as it is.
pub struct AmericanSpelling {}

pub fn (r AmericanSpelling) id() string {
	return '1.14'
}

pub fn (r AmericanSpelling) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for token in doc.unquoted_tokens() {
		if american := dictionary.american_spelling(token.text.to_lower()) {
			problems << Problem{
				rule:    r.id()
				line:    token.line
				col:     token.col
				message: '"${token.text}" is British English spelling (write "${match_case(american, token.text)}")'
			}
		}
	}
	return problems
}
