// Package document has the types that every parser produces and every rule
// checks. It doesn't depend on any other part of vernacular.
module document

import encoding.utf8

// Token is a word, number or punctuation mark, and where it starts in the
// input. line and col start at 1, and col counts characters, not bytes.
pub struct Token {
pub:
	text string
	line int
	col  int
}

// is_word is true for words and numbers, and false for punctuation.
pub fn (t Token) is_word() bool {
	for r in t.text.runes() {
		if utf8.is_letter(r) || utf8.is_number(r) {
			return true
		}
	}
	return false
}

pub struct Sentence {
pub:
	tokens []Token
}

// words is the sentence's tokens without its punctuation.
pub fn (s Sentence) words() []Token {
	return s.tokens.filter(it.is_word())
}

pub struct Paragraph {
pub:
	sentences []Sentence
}

pub struct Document {
pub:
	paragraphs []Paragraph
}

// dump shows how the document was split, for "vernacular --dump". Each
// sentence starts with the position of its first token, and its tokens are
// separated by "|".
pub fn (d Document) dump() string {
	mut lines := []string{}
	for i, paragraph in d.paragraphs {
		lines << 'paragraph ${i + 1}'
		for sentence in paragraph.sentences {
			first := sentence.tokens[0]
			texts := sentence.tokens.map(it.text)
			lines << '  sentence ${first.line}:${first.col} ${texts.join('|')}'
		}
	}
	return lines.map(it + '\n').join('')
}
