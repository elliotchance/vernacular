module rules

import document

// InclusiveLanguage is STE general recommendation GR-7: use gender-neutral
// language. It reports:
//
// - Gender-specific pronouns ("he", "she", "his", "her", ...), which STE
//   doesn't permit. This is an error.
// - "man" and "woman" (and their plurals), which STE permits only when they're
//   necessary, such as in a medical text. This is a warning.
//
// Capitalized words that don't start a sentence are names ("Isle of Man"), and
// a word in single quotes is a string ('he'), so they aren't reported. Quoted
// text isn't checked.
pub struct InclusiveLanguage {}

// "he/she" is two words, so it's reported twice.
const gendered_pronouns = ['he', 'she', 'him', 'his', 'her', 'hers', 'himself', 'herself']

const opening_single_quotes = ["'", '‘']
const closing_single_quotes = ["'", '’']

const gendered_nouns = {
	'man':   'person'
	'men':   'persons'
	'woman': 'person'
	'women': 'persons'
}

pub fn (r InclusiveLanguage) id() string {
	return 'GR-7'
}

pub fn (r InclusiveLanguage) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for tokens in doc.unquoted_sentences() {
		for i, token in tokens {
			word := token.text.to_lower()
			is_name := i > 0 && token.text[0].is_capital() && token.text.to_upper() != token.text
			// 'he' is a string in a text about code, such as SQL.
			in_single_quotes := i > 0 && i + 1 < tokens.len
				&& tokens[i - 1].text in opening_single_quotes
				&& tokens[i + 1].text in closing_single_quotes
			if is_name || in_single_quotes {
				continue
			}
			if word in gendered_pronouns {
				problems << Problem{
					rule:    r.id()
					line:    token.line
					col:     token.col
					message: '"${token.text}" is gender-specific (use a neutral word, such as the role of the person)'
				}
			} else if neutral := gendered_nouns[word] {
				choice := match_case(neutral, token.text)
				problems << Problem{
					rule:     r.id()
					line:     token.line
					col:      token.col
					message:  '"${token.text}" is gender-specific (use "${choice}", unless the text must be specific)'
					severity: .warning
				}
			}
		}
	}
	return problems
}
