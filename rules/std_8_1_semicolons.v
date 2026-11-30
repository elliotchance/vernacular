module rules

import document

// Semicolons is STE rule 8.1: don't use the semicolon. Write two sentences
// instead. Quoted text isn't checked, since it can't be changed.
pub struct Semicolons {}

pub fn (r Semicolons) id() string {
	return '8.1'
}

pub fn (r Semicolons) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for token in doc.unquoted_tokens() {
		if token.text == ';' {
			problems << Problem{
				rule:    r.id()
				line:    token.line
				col:     token.col
				message: 'do not use a semicolon (write two sentences)'
			}
		}
	}
	return problems
}
