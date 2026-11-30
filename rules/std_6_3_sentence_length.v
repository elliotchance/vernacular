module rules

import document

// DescriptionSentenceLength is STE rule 6.3: at most 25 words in each
// sentence of a description.
pub struct DescriptionSentenceLength {}

pub fn (r DescriptionSentenceLength) id() string {
	return '6.3'
}

pub fn (r DescriptionSentenceLength) check(doc document.Document, opts Options) []Problem {
	if opts.mode != .description {
		return []
	}
	return check_sentence_length(doc, r.id(), 25, 'descriptive')
}
