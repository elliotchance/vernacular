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

// check_sentence_length is shared with rule 6.3. Words are counted as rules
// 8.4 to 8.7 say, so the items of a vertical list and text in parentheses are
// sentences of their own.
fn check_sentence_length(doc document.Document, id string, max int, kind string) []Problem {
	mut problems := []Problem{}
	for paragraph in doc.paragraphs {
		for sentence in paragraph.sentences {
			check_sentence(mut problems, sentence, id, max, kind)
		}
	}
	return problems
}

fn check_sentence(mut problems []Problem, sentence document.Sentence, id string, max int, kind string) {
	count := sentence.word_count()
	if count > max {
		first := sentence.tokens[0]
		problems << Problem{
			rule:    id
			line:    first.line
			col:     first.col
			message: '${kind} sentence has ${count} words (max ${max})'
		}
	}
	for group in sentence.parentheses() {
		check_sentence(mut problems, group, id, max, kind)
	}
	for item in sentence.items {
		check_sentence(mut problems, item, id, max, kind)
	}
}
