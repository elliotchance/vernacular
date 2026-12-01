module rules

import document

// ActiveVoice is STE rule 3.6: use the active voice. In descriptive writing,
// the passive voice is permitted only when the agent (who or what does the
// action) is unknown.
//
// It reports the passive voice when "by" gives the agent: "the gear leg is
// held by the side stay". Then the agent can be the subject: "the side stay
// holds the gear leg". Without "by", "is closed" is usually a condition (rule
// 3.3 permits a past participle as an adjective), so it isn't reported. The
// passive voice with another auxiliary verb ("can be adjusted") is reported by
// rule 3.4.
pub struct ActiveVoice {}

pub fn (r ActiveVoice) id() string {
	return '3.6'
}

pub fn (r ActiveVoice) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for tags in tagged_sentences(doc, opts) {
		for i, t in tags {
			if t.aux != .be || t.word == 'being' {
				continue
			}
			// "can be adjusted", "is to be adjusted" and "has been adjusted"
			// are rule 3.4.
			before := previous(tags, i)
			after_modal := is_aux(tags, before, .modal) || is_word(tags, before, 'to')
			if (t.word == 'be' && after_modal) || (t.word == 'been' && is_aux(tags, before, .have)) {
				continue
			}
			j := skip_adverbs(tags, i + 1)
			if !is_verb_participle(tags, j) {
				continue
			}
			if is_word(tags, skip_adverbs(tags, j + 1), 'by') {
				text := span(tags, i, j)
				message := '"${text}" is the passive voice (make the agent after "by" the subject)'
				problems << warning(r.id(), t, message)
			}
		}
	}
	return problems
}
