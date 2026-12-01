module rules

import document

// VerbTenses is STE rule 3.2 (in part): use only the approved verb forms and
// tenses. It reports the progressive tenses ("is adjusting"). The perfect
// tenses are reported by rule 3.4.
pub struct VerbTenses {}

pub fn (r VerbTenses) id() string {
	return '3.2'
}

pub fn (r VerbTenses) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for tags in tagged_sentences(doc, opts) {
		for i, t in tags {
			if t.aux != .be || t.word == 'being' {
				continue
			}
			j := skip_adverbs(tags, i + 1)
			if j == tags.len || !tags[j].is_ing || tags[j].pos != .verb {
				continue
			}

			mut start := i
			mut tense := 'a progressive tense'
			mut use := 'the simple present, past or future tense'
			if t.word in ['am', 'is', 'are'] {
				tense, use = 'the present progressive tense', 'the simple present tense'
			} else if t.word in ['was', 'were'] {
				tense, use = 'the past progressive tense', 'the simple past tense'
			} else if t.word == 'be' && is_aux(tags, previous(tags, i), .modal) {
				start = previous(tags, i)
				if tags[start].word == 'will' {
					tense, use = 'the future progressive tense', 'the simple future tense'
				}
			} else if t.word == 'been' && is_aux(tags, previous(tags, i), .have) {
				start = previous(tags, i)
				tense = 'a perfect progressive tense'
			}
			text := span(tags, start, j)
			problems << warning(r.id(), tags[start], '"${text}" is ${tense} (use ${use})')
		}
	}
	return problems
}
