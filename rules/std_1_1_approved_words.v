module rules

import document

// ApprovedWords is STE rule 1.1: use only approved words, technical nouns and
// technical verbs. It reports words that the dictionary knows are not
// approved, with their approved alternatives.
//
// Words that aren't in the dictionary are only reported with --strict, since
// they can be technical nouns or technical verbs (rules 1.5 and 1.12), which
// need a project's own dictionary. Even then, these aren't reported:
//
// - Numbers, and words with digits ("36L7").
// - Units after a number ("20 kg").
// - Words in uppercase, which are usually abbreviations or labels ("NASA").
// - Capitalized words that don't start a sentence, which are usually names.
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
		// The longest phrase first, so that "in order to" is found before "in".
		mut n := opts.words.longest_phrase
		if n > tokens.len - i {
			n = tokens.len - i
		}
		for ; n > 0; n-- {
			words := tokens[i..i + n]
			if entry := opts.words.lookup(form_of(words)) {
				if !entry.is_approved() {
					text := words.map(it.text).join(' ')
					choices := quote_choices(entry.alternatives, text)
					problems << Problem{
						rule:    r.id()
						line:    words[0].line
						col:     words[0].col
						message: '"${text}" is not approved (use ${choices})'
					}
				}
				i += n
				continue outer
			}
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
	letters := text.runes().filter(it.str().to_upper() != it.str().to_lower())
	if letters.len >= 2 && text.to_upper() == text {
		return true
	}
	if i > 0 && text[0].is_capital() {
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
