module rules

import document

// SentenceLength limits the number of words in a sentence: 20 in a procedure
// and 25 in a description. Numbers count as words, punctuation doesn't.
pub struct SentenceLength {}

pub fn (r SentenceLength) id() string {
	return 'sentence-too-long'
}

pub fn (r SentenceLength) check(doc document.Document, opts Options) []Problem {
	max, kind := match opts.mode {
		.procedure { 20, 'procedural' }
		.description { 25, 'descriptive' }
	}

	mut problems := []Problem{}
	for paragraph in doc.paragraphs {
		for sentence in paragraph.sentences {
			words := sentence.words()
			if words.len > max {
				first := sentence.tokens[0]
				problems << Problem{
					rule:    r.id()
					line:    first.line
					col:     first.col
					message: '${kind} sentence has ${words.len} words (max ${max})'
				}
			}
		}
	}
	return problems
}
