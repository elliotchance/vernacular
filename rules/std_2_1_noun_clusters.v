module rules

import document
import tagger

// NounClusters is STE rule 2.1: write multi-word nouns of no more than three
// words. "Remove the engine transmission housing attachment bolts" has five.
// Write "Remove the bolts that attach the transmission housing to the engine".
//
// It finds groups of nouns and adjectives at the start of a sentence, and after
// an article, another determiner, a preposition or a verb. Words in uppercase
// together are a label, and count as one word ("the CROSS FEED port" has
// two). So does a phrase that the dictionary has as a noun: with "pressure
// relief valve | tn", "the fuel pump pressure relief valve" has three. A word with digits ("36L7") ends the group. So does a word that ends
// in "s", since it's usually the head noun ("bolts"), or a verb ("the fuel
// pump supplies fuel").
pub struct NounClusters {}

pub fn (r NounClusters) id() string {
	return '2.1'
}

pub fn (r NounClusters) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for tags in tagged_sentences(doc, opts) {
		mut i := 0
		for i < tags.len {
			if i > 0 && !starts_cluster(tags[i - 1]) {
				i++
				continue
			}
			end := cluster_end(tags, i)
			count := cluster_words(tags[i..end])
			if count > 3 {
				text := span(tags, i, end - 1)
				message := '"${text}" is a multi-word noun of ${count} words (max 3)'
				problems << warning(r.id(), tags[i], message)
			}
			i = if end > i { end } else { i + 1 }
		}
	}
	return problems
}

// starts_cluster is true if a group of nouns can start after t.
fn starts_cluster(t tagger.Tag) bool {
	return (t.pos == .determiner && t.word != 'that') || t.pos == .preposition
		|| (t.pos == .verb && t.aux == .none)
}

// cluster_end is the index after the nouns and adjectives that start at i.
// "-ing" and "-ed" forms can be modifiers in the group ("door operating rod"),
// but not its last word.
fn cluster_end(tags []tagger.Tag, i int) int {
	mut j := i
	for j < tags.len {
		t := tags[j]
		ends_with_s := t.word.ends_with('s') && !t.word.ends_with('ss')
		is_modifier := t.pos in [.noun, .adjective, .unknown]
			|| (t.pos == .verb && t.aux == .none && (t.is_ing || t.is_participle))
			|| (j > i && is_head_noun(tags, j))
		// A word with digits ("36L7") or a contraction ("that's") ends the group.
		if !is_modifier || !t.token.is_word() || t.token.text.runes().any(it >= `0` && it <= `9`)
			|| t.word.contains("'") {
			break
		}
		j++
		if ends_with_s {
			break
		}
	}
	for j > i && tags[j - 1].pos == .verb && !is_head_noun(tags, j - 1) {
		j--
	}
	return j
}

// is_head_noun is true if tags[j] looks like a verb ("tags") but ends a group
// of nouns, since a noun or an article doesn't come after it.
fn is_head_noun(tags []tagger.Tag, j int) bool {
	t := tags[j]
	if t.pos != .verb || t.aux != .none || !t.word.ends_with('s') {
		return false
	}
	return j + 1 == tags.len || tags[j + 1].pos in [.punctuation, .preposition, .conjunction, .verb]
}

// cluster_words is the number of words, with words in uppercase together as
// one, and a phrase that the dictionary has as a noun as one.
fn cluster_words(tags []tagger.Tag) int {
	mut count := 0
	for i, t in tags {
		if t.continues_phrase {
			continue
		}
		is_upper := t.token.text.len > 1 && t.token.text.to_upper() == t.token.text
		previous_upper := i > 0 && tags[i - 1].token.text.len > 1
			&& tags[i - 1].token.text.to_upper() == tags[i - 1].token.text
		if !(is_upper && previous_upper) {
			count++
		}
	}
	return count
}
