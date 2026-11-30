module rules

import document

// LatinAbbreviations is STE general recommendation GR-6: don't use Latin
// abbreviations, since readers may not know them. Write the English words.
pub struct LatinAbbreviations {}

struct LatinAbbreviation {
	// The tokens, in lowercase.
	tokens []string
	// What to write instead.
	instead string
}

// "etc", "viz" and "cf" are tokens without their ".", since the parser lets a
// "." after them end a sentence.
const latin_abbreviations = [
	LatinAbbreviation{['e.g.'], 'write "for example"'},
	LatinAbbreviation{['i.e.'], 'write "that is"'},
	LatinAbbreviation{['etc'], 'write all the items, or "and other ..."'},
	LatinAbbreviation{['viz'], 'write "that is"'},
	LatinAbbreviation{['cf'], 'write "refer to"'},
	LatinAbbreviation{['et', 'al'], 'write "and others"'},
	LatinAbbreviation{['n.b.'], 'write "note"'},
]

pub fn (r LatinAbbreviations) id() string {
	return 'GR-6'
}

pub fn (r LatinAbbreviations) check(doc document.Document, opts Options) []Problem {
	tokens := doc.unquoted_tokens()
	mut problems := []Problem{}
	for i, token in tokens {
		for abbreviation in latin_abbreviations {
			n := abbreviation.tokens.len
			if i + n > tokens.len {
				continue
			}
			if tokens[i..i + n].map(it.text.to_lower()) == abbreviation.tokens {
				mut text := tokens[i..i + n].map(it.text).join(' ')
				if !text.ends_with('.') && i + n < tokens.len && tokens[i + n].text == '.' {
					text += '.'
				}
				problems << Problem{
					rule:    r.id()
					line:    token.line
					col:     token.col
					message: '"${text}" is a Latin abbreviation (${abbreviation.instead})'
				}
			}
		}
	}
	return problems
}
