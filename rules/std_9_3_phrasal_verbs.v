module rules

import dictionary
import document

// PhrasalVerbs is STE rule 9.3: don't use two approved words together to make
// a phrasal verb, which has a different meaning from its words: "put out the
// fire" is "extinguish the fire". It reports the phrasal verbs in vernacular's
// list (dictionary/phrasal_verbs.txt), with an alternative.
//
// "Put out" can also have its concrete meaning ("put out the cat"), so these
// are warnings. A phrasal verb that a project's dictionary approves isn't
// reported.
pub struct PhrasalVerbs {}

const phrasal_verbs = dictionary.phrasal_verbs()

pub fn (r PhrasalVerbs) id() string {
	return '9.3'
}

pub fn (r PhrasalVerbs) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for tokens in doc.unquoted_sentences() {
		mut i := 0
		for i < tokens.len {
			phrase := phrase_at(tokens, i, phrasal_verbs) or {
				i++
				continue
			}
			i += phrase.len
			if entry := opts.words.lookup(form_of(tokens[i - phrase.len..i])) {
				if entry.is_approved() {
					continue
				}
			}
			choices := quote_choices(phrase.entry.alternatives, phrase.text)
			token := tokens[i - phrase.len]
			problems << Problem{
				rule:     r.id()
				line:     token.line
				col:      token.col
				message:  '"${phrase.text}" is a phrasal verb (use ${choices})'
				severity: .warning
			}
		}
	}
	return problems
}
