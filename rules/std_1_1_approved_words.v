module rules

import dictionary
import document

// ApprovedWords is STE rule 1.1: use only approved words, technical nouns and
// technical verbs. It reports words that the dictionary knows are not
// approved, with their approved alternatives. It does not report names,
// because you must write a name as it is:
//
// - A word in uppercase, in a sentence with lowercase letters, is an
//   abbreviation, a label or a name in code ("MODIFIES SQL DATA").
// - A capitalized word that is not the first word of the sentence (or of the
//   text after a ":") is a name ("a Terminate message").
//
// A sentence in uppercase ("ENSURE THAT THE VALVE IS CLOSED") has no names.
// A heading in title case ("Utilize The Wrench") also has no names. In a
// heading, all words except the small words have a capital letter.
//
// Words that aren't in the dictionary are only reported with --strict, since
// they can be technical nouns or technical verbs (rules 1.5 and 1.12), which
// need a project's own dictionary. Even then, these aren't reported:
//
// - Numbers, and words with digits ("36L7").
// - Units after a number ("20 kg").
// - Names, as above.
// - Words in uppercase, which are usually abbreviations or labels ("NASA").
// - Contractions, which rule 4.2 reports.
//
// A possessive is looked up without its "'s", and a hyphenated word is known
// if each of its parts is. Quoted text isn't checked, since it can't be
// changed.
pub struct ApprovedWords {}

pub fn (r ApprovedWords) id() string {
	return '1.1'
}

pub fn (r ApprovedWords) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for tokens in doc.unquoted_sentences() {
		r.check_sentence(mut problems, tokens, opts)
	}
	return problems
}

fn (r ApprovedWords) check_sentence(mut problems []Problem, tokens []document.Token, opts Options) {
	mut i := 0
	outer: for i < tokens.len {
		if phrase := phrase_at(tokens, i, opts.words) {
			if is_name_at(tokens, i) {
				i++
				continue outer
			}
			if !phrase.entry.is_approved() {
				choices := quote_choices(phrase.entry.alternatives, phrase.text)
				problems << Problem{
					rule:    r.id()
					line:    tokens[i].line
					col:     tokens[i].col
					message: '"${phrase.text}" is not approved (use ${choices})'
				}
			}
			i += phrase.len
			continue outer
		}

		if opts.strict && !is_known(tokens, i, opts) {
			token := tokens[i]
			problems << Problem{
				rule:    r.id()
				line:    token.line
				col:     token.col
				message: '"${token.text}" is not in the dictionary'
			}
		}
		i++
	}
}

// Phrase is a word or phrase in a dictionary, found in a sentence.
struct Phrase {
	entry dictionary.Entry
	// The phrase as it's written.
	text string
	// The number of tokens.
	len int
}

// phrase_at is the longest phrase in words that starts at tokens[i], so that
// "in order to" is found before "in".
fn phrase_at(tokens []document.Token, i int, words dictionary.Dictionary) ?Phrase {
	mut n := words.longest_phrase
	if n > tokens.len - i {
		n = tokens.len - i
	}
	for ; n > 0; n-- {
		phrase := tokens[i..i + n]
		if entry := words.lookup(form_of(phrase)) {
			return Phrase{
				entry: entry
				text:  phrase.map(it.text).join(' ')
				len:   n
			}
		}
	}
	return none
}

fn form_of(tokens []document.Token) string {
	return tokens.map(it.text.to_lower().replace('’', "'")).join(' ')
}

// is_known is true if the token at i doesn't need to be in the dictionary,
// or is in it.
fn is_known(tokens []document.Token, i int, opts Options) bool {
	token := tokens[i]
	text := token.text.replace('’', "'")
	if !token.is_word() || text.runes().any(it >= `0` && it <= `9`) {
		return true
	}
	if i > 0 && document.is_number(tokens[i - 1].text) && document.is_unit(text) {
		return true
	}
	if document.is_uppercase(text) || is_name_at(tokens, i) {
		return true
	}

	mut word := text.to_lower()
	if word.ends_with("'s") {
		word = word.all_before_last("'s")
	} else if word.contains("'") {
		return true
	}
	if _ := opts.words.lookup(word) {
		return true
	}
	if word.contains('-') {
		return word.split('-').all(opts.words.lookup(it) != none)
	}
	return false
}

// small_words are the words that do not have a capital letter in a heading.
const small_words = ['a', 'an', 'the', 'and', 'or', 'nor', 'but', 'as', 'at', 'by', 'for', 'from',
	'in', 'into', 'of', 'on', 'onto', 'per', 'to', 'via', 'vs', 'with']

// is_name_at is true if the word at i is a name. Do not find a name in the
// dictionary. Refer to ApprovedWords.
fn is_name_at(tokens []document.Token, i int) bool {
	text := tokens[i].text
	if !tokens.any(it.is_word() && document.has_lowercase(it.text)) {
		return false
	}
	if document.is_uppercase(text) {
		return true
	}
	if !text[0].is_capital() || starts_sentence(tokens, i) || is_title_case(tokens) {
		return false
	}
	return true
}

// starts_sentence is true if there is no word before i. It is also true if
// the word at i is after a ":".
fn starts_sentence(tokens []document.Token, i int) bool {
	if i > 0 && tokens[i - 1].text == ':' {
		return true
	}
	return !tokens[..i].any(it.is_word())
}

// is_title_case is true for a heading, such as "Testing and Fault Isolation".
// All words except the small words must have a capital letter. Two or more
// words must have a capital letter.
fn is_title_case(tokens []document.Token) bool {
	words := tokens.filter(it.is_word() && !document.is_number(it.text))
	capitalized := words.filter(it.text[0].is_capital())
	return capitalized.len >= 2 && words.all(it.text[0].is_capital()
		|| it.text.to_lower() in small_words)
}
