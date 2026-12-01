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

// Sentence is a sentence, or an item of a vertical list. A sentence that
// introduces a vertical list (usually ending with ":") has the list's items.
// A list without one has no tokens, only items.
pub struct Sentence {
pub:
	tokens []Token
	items  []Sentence
}

// first is the first token of the sentence, or of its first item.
pub fn (s Sentence) first() ?Token {
	if s.tokens.len > 0 {
		return s.tokens[0]
	}
	for item in s.items {
		if t := item.first() {
			return t
		}
	}
	return none
}

pub struct Paragraph {
pub:
	sentences []Sentence
}

// first is the first token of the paragraph.
pub fn (p Paragraph) first() ?Token {
	for sentence in p.sentences {
		if t := sentence.first() {
			return t
		}
	}
	return none
}

pub struct Document {
pub:
	paragraphs []Paragraph
}

// tokens is every token in the document, in order.
pub fn (d Document) tokens() []Token {
	mut tokens := []Token{}
	for paragraph in d.paragraphs {
		for sentence in paragraph.sentences {
			sentence_tokens(mut tokens, sentence)
		}
	}
	return tokens
}

fn sentence_tokens(mut tokens []Token, s Sentence) {
	tokens << s.tokens
	for item in s.items {
		sentence_tokens(mut tokens, item)
	}
}

// unquoted_sentences is the tokens of each sentence and list item in the
// document, without quoted text, such as a label or text on a screen, which
// can't be changed. Quoted text is between “ and ”, or between two " in the
// same sentence.
pub fn (d Document) unquoted_sentences() [][]Token {
	mut sentences := [][]Token{}
	for paragraph in d.paragraphs {
		for sentence in paragraph.sentences {
			unquoted_sentence(mut sentences, sentence)
		}
	}
	return sentences
}

// unquoted_tokens is the tokens of unquoted_sentences, in order.
pub fn (d Document) unquoted_tokens() []Token {
	mut tokens := []Token{}
	for sentence in d.unquoted_sentences() {
		tokens << sentence
	}
	return tokens
}

fn unquoted_sentence(mut sentences [][]Token, s Sentence) {
	tokens := s.unquoted()
	if tokens.len > 0 {
		sentences << tokens
	}
	for item in s.items {
		unquoted_sentence(mut sentences, item)
	}
}

// unquoted is the sentence's tokens without quoted text (and without its list
// items).
pub fn (s Sentence) unquoted() []Token {
	mut tokens := []Token{}
	mut i := 0
	for i < s.tokens.len {
		text := s.tokens[i].text
		if text == '“' || text == '"' {
			close := if text == '“' { '”' } else { '"' }
			if end := find_token(s.tokens, i + 1, close) {
				i = end + 1
				continue
			}
		}
		tokens << s.tokens[i]
		i++
	}
	return tokens
}

// dump shows how the document was split, for "vernacular --dump". Each
// sentence, list item and text in parentheses starts with its position and
// its word count, then its tokens separated by "|".
pub fn (d Document) dump() string {
	mut lines := []string{}
	for i, paragraph in d.paragraphs {
		lines << 'paragraph ${i + 1}'
		for sentence in paragraph.sentences {
			dump_sentence(mut lines, sentence, 'sentence', '  ')
		}
	}
	return lines.map(it + '\n').join('')
}

fn dump_sentence(mut lines []string, s Sentence, kind string, indent string) {
	if s.tokens.len == 0 {
		lines << '${indent}list'
	} else {
		first := s.tokens[0]
		count := plural(s.word_count(), 'word')
		texts := s.tokens.map(it.text).join('|')
		lines << '${indent}${kind} ${first.line}:${first.col} [${count}] ${texts}'
	}
	for group in s.parentheses() {
		dump_sentence(mut lines, group, 'parentheses', indent + '  ')
	}
	for item in s.items {
		dump_sentence(mut lines, item, 'item', indent + '  ')
	}
}

fn plural(n int, word string) string {
	return if n == 1 { '1 ${word}' } else { '${n} ${word}s' }
}
