module rules

import document

// AuxiliaryVerbs is STE rule 3.4: don't use auxiliary verbs to make complex
// verb constructions. It reports:
//
// - The perfect tenses: "has adjusted", "had adjusted", "will have adjusted".
// - The passive voice with a modal verb or "to be": "can be adjusted", "must
//   be adjusted", "is to be installed".
pub struct AuxiliaryVerbs {}

pub fn (r AuxiliaryVerbs) id() string {
	return '3.4'
}

pub fn (r AuxiliaryVerbs) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for tags in tagged_sentences(doc, opts) {
		for i, t in tags {
			// have + participle
			if t.aux == .have && t.word != 'having' {
				mut j := skip_adverbs(tags, i + 1)
				if j == tags.len || !tags[j].is_participle {
					continue
				}
				if tags[j].word == 'been' {
					// "has been operating" is rule 3.2. "has been removed" is
					// also the passive voice.
					k := skip_adverbs(tags, j + 1)
					if k < tags.len && tags[k].is_ing && tags[k].pos == .verb {
						continue
					}
					if is_verb_participle(tags, k) {
						j = k
					}
				}

				mut start := i
				mut tense := 'the present perfect tense'
				mut use := 'the simple past tense'
				if is_aux(tags, previous(tags, i), .modal) {
					start = previous(tags, i)
					if tags[start].word == 'will' {
						tense, use = 'the future perfect tense', 'the simple future tense'
					} else {
						tense = 'a perfect tense'
					}
				} else if t.word == 'had' {
					tense = 'the past perfect tense'
				}
				text := span(tags, start, j)
				problems << warning(r.id(), tags[start], '"${text}" is ${tense} (use ${use})')
				continue
			}

			// modal + be + participle
			mut be := -1
			if t.aux == .modal {
				be = skip_adverbs(tags, i + 1)
				if !is_word(tags, be, 'be') {
					continue
				}
			} else if t.aux == .be && t.word in ['am', 'is', 'are', 'was', 'were'] {
				// be + to be + participle
				to := skip_adverbs(tags, i + 1)
				if !is_word(tags, to, 'to') || !is_word(tags, to + 1, 'be') {
					continue
				}
				be = to + 1
			} else {
				continue
			}
			j := skip_adverbs(tags, be + 1)
			if is_verb_participle(tags, j) {
				text := span(tags, i, j)
				message := '"${text}" is a complex verb construction in the passive voice (use the active voice)'
				problems << warning(r.id(), t, message)
			}
		}
	}
	return problems
}
