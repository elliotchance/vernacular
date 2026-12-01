module rules

import document

// ParagraphLength is STE rule 6.6: at most six sentences in each paragraph of
// a description. A sentence and its vertical list count as one sentence.
pub struct ParagraphLength {}

pub fn (r ParagraphLength) id() string {
	return '6.6'
}

pub fn (r ParagraphLength) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for paragraph in doc.paragraphs {
		if paragraph_mode(paragraph, opts) == .description && paragraph.sentences.len > 6 {
			first := paragraph.first() or { continue }
			problems << Problem{
				rule:    r.id()
				line:    first.line
				col:     first.col
				message: 'paragraph has ${paragraph.sentences.len} sentences (max 6)'
			}
		}
	}
	return problems
}
