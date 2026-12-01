module rules

import document
import tagger

// IngForms is STE rule 3.5: use the "-ing" form of a verb only as a technical
// noun or as a modifier in a technical noun. These aren't reported:
//
// - Words that the dictionary has, approved or not: "opening" is an approved
//   noun, and rule 1.1 reports the words that aren't approved. That includes
//   the words of a phrase that it has as a noun: "grouping error | tn".
// - Words after an article or other determiner, which are nouns or modifiers
//   in a technical noun: "the bushing", "a grinding wheel".
// - Words before a noun, at the start of a sentence or in a noun phrase,
//   which are modifiers in a technical noun: "warning lights", "install new
//   polishing discs". After a preposition or a conjunction ("before
//   installing seals"), they're reported.
// - Common technical nouns that end in "-ing", which the tagger knows:
//   "housing", "fitting".
// - Hyphenated words: "air-conditioning system".
// - Capitalized words that don't start the sentence, and headings, where every
//   word but the articles, prepositions and conjunctions is capitalized:
//   "Testing and Fault Isolation".
// - A progressive tense ("is adjusting"), which rule 3.2 reports.
pub struct IngForms {}

pub fn (r IngForms) id() string {
	return '3.5'
}

pub fn (r IngForms) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for tags in tagged_sentences(doc, opts) {
		if is_heading(tags) {
			continue
		}
		for i, t in tags {
			if !t.is_ing || t.pos != .verb || t.in_dictionary {
				continue
			}
			if i > 0 && t.token.text[0].is_capital() {
				continue
			}
			before := previous(tags, i)
			if is_aux(tags, before, .be) && tags[before].word != 'being' {
				continue
			}
			if before >= 0 && tags[before].pos == .determiner {
				continue
			}
			in_noun_phrase := before < 0
				|| tags[before].pos !in [.preposition, .conjunction, .punctuation]
			if in_noun_phrase && i + 1 < tags.len && tags[i + 1].pos in [.noun, .unknown] {
				continue
			}
			problems << warning(r.id(), t,
				'"${t.token.text}" is the "-ing" form of a verb (use a different verb form)')
		}
	}
	return problems
}

// is_heading is true if there's only one word, or every word but the
// articles, prepositions and conjunctions is capitalized.
fn is_heading(tags []tagger.Tag) bool {
	words := tags.filter(it.pos !in [.punctuation, .number])
	small := [tagger.Pos.determiner, .preposition, .conjunction]
	return words.len == 1 || words.all(it.token.text[0].is_capital()
		|| (it.pos in small && it.word.len <= 4))
}
