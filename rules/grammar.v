module rules

import document
import tagger

// The rules about verbs (3.2, 3.4, 3.5 and 3.6) use the tagger, which guesses,
// so they report warnings. Each construction is reported by one rule only:
//
// - 3.2: progressive tenses ("is adjusting").
// - 3.4: perfect tenses ("has adjusted"), and the passive voice with another
//   auxiliary verb ("can be adjusted", "is to be installed").
// - 3.5: other "-ing" forms ("before installing").
// - 3.6: the passive voice with an agent ("is held by the stay").

// tagged_sentences is each unquoted sentence, tagged.
fn tagged_sentences(doc document.Document, opts Options) [][]tagger.Tag {
	return doc.unquoted_sentences().map(tagger.tag(it, opts.words))
}

// skip_adverbs is the index of the first tag from i that isn't an adverb
// ("not", "fully"), or tags.len.
fn skip_adverbs(tags []tagger.Tag, i int) int {
	mut j := i
	for j < tags.len && tags[j].pos == .adverb {
		j++
	}
	return j
}

// previous is the index of the tag before i that isn't an adverb, or -1.
fn previous(tags []tagger.Tag, i int) int {
	mut j := i - 1
	for j >= 0 && tags[j].pos == .adverb {
		j--
	}
	return j
}

// is_aux is true if tags[i] is the auxiliary verb.
fn is_aux(tags []tagger.Tag, i int, aux tagger.Aux) bool {
	return i >= 0 && i < tags.len && tags[i].aux == aux
}

fn is_word(tags []tagger.Tag, i int, word string) bool {
	return i >= 0 && i < tags.len && tags[i].word == word
}

// is_verb_participle is true if tags[i] is a past participle that is used as
// a verb, and not an adjective (rule 3.3) that the dictionary has, such as
// "damaged".
fn is_verb_participle(tags []tagger.Tag, i int) bool {
	return i < tags.len && tags[i].is_participle && tags[i].pos != .adjective
}

// span is the text of tags[from] to tags[to].
fn span(tags []tagger.Tag, from int, to int) string {
	return tags[from..to + 1].map(it.token.text).join(' ')
}

fn warning(rule string, t tagger.Tag, message string) Problem {
	return Problem{
		rule:     rule
		line:     t.token.line
		col:      t.token.col
		message:  message
		severity: .warning
	}
}
