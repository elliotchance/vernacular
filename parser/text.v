module parser

import document { Document, Paragraph, Sentence, Token }
import encoding.utf8

// Abbreviations without a "." inside them, whose "." doesn't end a sentence.
// Abbreviations with one (such as "e.g.") are found without this list.
const abbreviations = ['approx', 'fig', 'vs']

// TextParser reads plain text. Paragraphs are separated by blank lines, and
// sentences end with ".", "!" or "?".
pub struct TextParser {}

pub fn (p TextParser) parse(src string) Document {
	mut b := Builder{}
	runes := src.runes()
	mut i := 0
	mut line := 1
	mut col := 1
	// The number of line breaks since the last token. Two or more is a blank
	// line, which ends the paragraph.
	mut newlines := 0

	for i < runes.len {
		r := runes[i]

		if r == `\n` {
			newlines++
			if newlines == 2 {
				b.end_paragraph()
			}
			i++
			line++
			col = 1
			continue
		}

		if r == ` ` || r == `\t` || r == `\r` {
			i++
			col++
			continue
		}

		newlines = 0

		if is_word_char(r) {
			// A word continues across ".", "'", "-" and "’" when a letter or
			// digit follows, so "1.5", "don't" and "e.g" are one token.
			mut j := i + 1
			for j < runes.len {
				if is_word_char(runes[j]) {
					j++
				} else if runes[j] in [`.`, `'`, `-`, `’`] && j + 1 < runes.len
					&& is_word_char(runes[j + 1]) {
					j += 2
				} else {
					break
				}
			}

			mut text := runes[i..j].string()
			if j < runes.len && runes[j] == `.` && is_abbreviation(text) {
				text += '.'
				j++
			}

			b.add(Token{text, line, col})
			col += j - i
			i = j
			continue
		}

		b.add(Token{r.str(), line, col})
		i++
		col++
		if r in [`.`, `!`, `?`] {
			b.end_sentence()
		}
	}

	b.end_paragraph()
	return Document{
		paragraphs: b.paragraphs
	}
}

fn is_word_char(r rune) bool {
	return utf8.is_letter(r) || utf8.is_number(r)
}

// is_abbreviation is true if text followed by "." is an abbreviation. "e.g"
// and "U.S" are, because they have a "." inside them, but "1.5" isn't.
fn is_abbreviation(text string) bool {
	if text.to_lower() in abbreviations {
		return true
	}
	return text.contains('.') && text.runes().any(utf8.is_letter(it))
}

// Builder collects tokens into sentences and sentences into paragraphs.
struct Builder {
mut:
	paragraphs []Paragraph
	sentences  []Sentence
	tokens     []Token
}

fn (mut b Builder) add(token Token) {
	b.tokens << token
}

fn (mut b Builder) end_sentence() {
	if b.tokens.len > 0 {
		b.sentences << Sentence{
			tokens: b.tokens
		}
		b.tokens = []Token{}
	}
}

fn (mut b Builder) end_paragraph() {
	b.end_sentence()
	if b.sentences.len > 0 {
		b.paragraphs << Paragraph{
			sentences: b.sentences
		}
		b.sentences = []Sentence{}
	}
}
