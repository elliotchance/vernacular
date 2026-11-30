module rules

import document

// ProcedureSentenceLength is STE rule 5.1: at most 20 words in each sentence
// of a procedure.
pub struct ProcedureSentenceLength {}

pub fn (r ProcedureSentenceLength) id() string {
	return '5.1'
}

pub fn (r ProcedureSentenceLength) check(doc document.Document, opts Options) []Problem {
	if opts.mode != .procedure {
		return []
	}
	return check_sentence_length(doc, r.id(), 20, 'procedural')
}

// check_sentence_length is shared with rule 6.3. Numbers count as words,
// punctuation doesn't.
fn check_sentence_length(doc document.Document, id string, max int, kind string) []Problem {
	mut problems := []Problem{}
	for paragraph in doc.paragraphs {
		for sentence in paragraph.sentences {
			words := sentence.words()
			if words.len > max {
				first := sentence.tokens[0]
				problems << Problem{
					rule:    id
					line:    first.line
					col:     first.col
					message: '${kind} sentence has ${words.len} words (max ${max})'
				}
			}
		}
	}
	return problems
}
