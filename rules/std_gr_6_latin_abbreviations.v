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
	// Whether a "." must be after the tokens. Without the ".", "viz" and "cf"
	// are usually other words or names, such as "data viz" or the Unicode
	// category "Cf".
	needs_period bool
}

// "etc", "viz" and "cf" are tokens without their ".", since the parser lets a
// "." after them end a sentence.
const latin_abbreviations = [
	LatinAbbreviation{['e.g.'], 'write "for example"', false},
	LatinAbbreviation{['i.e.'], 'write "that is"', false},
	LatinAbbreviation{['etc'], 'write all the items, or "and other ..."', false},
	LatinAbbreviation{['viz'], 'write "that is"', true},
	LatinAbbreviation{['cf'], 'write "refer to"', true},
	LatinAbbreviation{['et', 'al'], 'write "and others"', false},
	LatinAbbreviation{['n.b.'], 'write "note"', false},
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
				has_period := i + n < tokens.len && tokens[i + n].text == '.'
				if abbreviation.needs_period && !has_period {
					continue
				}
				mut text := tokens[i..i + n].map(it.text).join(' ')
				if !text.ends_with('.') && has_period {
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
