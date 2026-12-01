module rules

import document

// DescriptionSentenceLength is STE rule 6.3: at most 25 words in each
// sentence of a description, and of a note (rule 5.5).
pub struct DescriptionSentenceLength {}

pub fn (r DescriptionSentenceLength) id() string {
	return '6.3'
}

pub fn (r DescriptionSentenceLength) check(doc document.Document, opts Options) []Problem {
	return check_sentence_length(doc, opts, .description, r.id(), 25, 'descriptive')
}
