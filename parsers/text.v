module parsers

import document { Document, Paragraph, Sentence, Token }
import encoding.utf8

// Abbreviations without a "." inside them, whose "." does not end a sentence.
// Abbreviations with one (such as "U.S.") are found without this list.
const abbreviations = ['approx', 'dr', 'fig', 'mr', 'mrs', 'ms', 'prof', 'vs']

// Abbreviations with a "." inside them that do not end a sentence, because
// more text always follows them ("e.g. The Foo class").
const joining_abbreviations = ['e.g', 'i.e', 'n.b']

// Words that usually start a sentence, and not a name. After an abbreviation
// of single letters, they show that the "." ends the sentence ("such as T.A.
// But ..."), but other words do not ("U.S. Army").
const sentence_starts = ['A', 'All', 'An', 'And', 'As', 'At', 'But', 'Each', 'For', 'He', 'How',
	'If', 'In', 'It', 'Its', 'No', 'On', 'Or', 'She', 'So', 'Some', 'That', 'The', 'Then', 'There',
	'These', 'They', 'This', 'Those', 'To', 'We', 'What', 'When', 'Where', 'Which', 'While', 'Who',
	'You']

// Punctuation after a sentence's ".", "!" or "?" that is still part of it.
const closing_marks = [`)`, `]`, `”`, `"`, `’`]

// Markers at the start of a line for an item of a vertical list, when a space
// follows them.
const bullets = [`-`, `*`, `•`, `–`, `—`]

// TextParser reads plain text. Paragraphs are separated by blank lines, and
// sentences end with ".", "!" or "?".
//
// A line that starts with a list marker ("-", "*", "•", "1.", "a)", "A.", "(1)")
// starts an item of a vertical list, and the marker isn't a token (STE
// doesn't count step numbers as words). The items belong to the sentence
// before them, unless it has ended. An item continues on the indented lines
// after it, and can end with ".", "!" or "?". The list ends at a blank line, or
// a line that isn't indented and isn't an item.
//
// A character in single quotes, such as ';' or '*/', is one token, which
// names the character (see quoted_character_end).
pub struct TextParser {}

pub fn (p TextParser) parse(src string) Document {
	return parse_text(plain_text(src))
}

// parse_text reads text, which keeps the position of each character in the
// input. It's shared by every parser.
fn parse_text(t Text) Document {
	mut b := Builder{}
	runes := t.runes
	mut i := 0
	// The number of line breaks since the last token. Two or more is a blank
	// line, which ends the paragraph.
	mut newlines := 0
	mut line_start := true
	mut indented := false
	// The closing quotation mark, while in quoted text, whose ".", "!" and "?"
	// don't end the sentence: "Use ``DROP SCHEMA ... CASCADE``."
	mut closing_quote := rune(0)

	for i < runes.len {
		r := runes[i]

		if r == `\n` {
			newlines++
			if newlines == 2 {
				b.end_paragraph()
				closing_quote = 0
			}
			i++
			line_start = true
			indented = false
			continue
		}

		if r == ` ` || r == `\t` || r == `\r` {
			if line_start {
				indented = true
			}
			i++
			continue
		}

		newlines = 0

		if line_start {
			line_start = false
			marker := list_marker(runes, i)
			if marker > 0 {
				b.start_item()
				i += marker
				continue
			}
			if !indented {
				b.end_list()
			}
		}

		// A word can start with "." after a space: ".gitignore".
		dot_word := r == `.` && i + 1 < runes.len && is_word_char(runes[i + 1])
			&& (i == 0 || runes[i - 1] in [` `, `\t`, `\n`, `(`, `"`, `“`, `/`, `'`, `‘`])
		if is_word_char(r) || dot_word {
			// A word continues across ".", "'", "-", "’" and "_" when a letter
			// or digit follows, so "1.5", "don't", "e.g" and "snake_case" are
			// one token. A
			// number continues across "," before three digits: "2,000".
			mut j := i + 1
			for j < runes.len {
				if is_word_char(runes[j]) {
					j++
				} else if runes[j] in [`.`, `'`, `-`, `’`, `_`] && j + 1 < runes.len
					&& is_word_char(runes[j + 1]) {
					j += 2
				} else if runes[j] == `,` && is_digit(runes[j - 1]) && is_thousands(runes, j + 1) {
					j += 4
				} else {
					break
				}
			}

			mut text := runes[i..j].string()
			if j < runes.len && runes[j] == `.` && (is_abbreviation_before(text, runes, j + 1)
				|| is_number_abbreviation(text, runes, j + 1)) {
				text += '.'
				j++
			}

			b.add(Token{text, t.lines[i], t.cols[i]})
			i = j
			continue
		}

		// A character in single quotes (';', '*/', '\n') is one token. It is
		// the name of the character, not punctuation of the sentence. Thus a
		// ';' is not a semicolon, and a '.' does not end the sentence.
		quoted_end := quoted_character_end(runes, i)
		if quoted_end > 0 {
			b.add(Token{runes[i..quoted_end].string(), t.lines[i], t.cols[i]})
			i = quoted_end
			continue
		}

		// An ellipsis ("..." or "…") is something left out, usually in the
		// middle of a sentence ("X BETWEEN ... AND ..."). It ends the sentence
		// only before a word that starts a sentence ("... The").
		if (r == `.` && i + 1 < runes.len && runes[i + 1] == `.`) || r == `…` {
			mut j := i + 1
			for r == `.` && j < runes.len && runes[j] == `.` {
				j++
			}
			b.add(Token{runes[i..j].string(), t.lines[i], t.cols[i]})
			i = j
			if starts_sentence(runes, i) {
				b.end_sentence()
			}
			continue
		}
		b.add(Token{r.str(), t.lines[i], t.cols[i]})
		i++
		if closing_quote != 0 && r == closing_quote {
			closing_quote = 0
		} else if closing_quote == 0 && r in [`"`, `“`] {
			close := if r == `"` { `"` } else { `”` }
			if has_closing_quote(runes, i, close) {
				closing_quote = close
			}
		}
		if r in [`.`, `!`, `?`] && closing_quote == 0 {
			for i < runes.len && runes[i] in closing_marks {
				b.add(Token{runes[i].str(), t.lines[i], t.cols[i]})
				i++
			}
			b.end_sentence()
		}
	}

	b.end_paragraph()
	return Document{
		paragraphs: b.paragraphs
	}
}

// starts_sentence is true if the next word after i (after spaces) is
// capitalized, such as "The", but not "AND" or "and".
fn starts_sentence(runes []rune, i int) bool {
	word := following_word(runes, i).runes()
	return word.len > 1 && word[0].str() != word[0].str().to_lower()
		&& word[1..].any(it.str() != it.str().to_upper())
}

// has_closing_quote is true if close is after i, in the same paragraph, so
// that a single '"' (an inch mark) isn't the start of quoted text.
fn has_closing_quote(runes []rune, i int, close rune) bool {
	for j in i .. runes.len {
		if runes[j] == close {
			return true
		}
		if runes[j] == `\n` && j + 1 < runes.len && runes[j + 1] == `\n` {
			return false
		}
	}
	return false
}

// quoted_character_end is the index after the quoted character at i, or 0
// if there is no quoted character at i. A quoted character is one or more
// characters in single quotes ("'" or "‘ ’"), with no spaces, letters or
// digits, such as ';' or '*/'. An escape sequence, such as '\n' or '\'', is
// also a quoted character.
//
// Text with letters is not a quoted character. Thus an apostrophe stays as it
// is: "it's", "users' files", "rock 'n' roll". Words in single quotes ('quoted
// words') are also checked as usual, because they are usually part of the
// sentence. A "'" after a letter or a digit is an apostrophe ("users'"), so it
// cannot start a quoted character.
fn quoted_character_end(runes []rune, i int) int {
	r := runes[i]
	if r !in [`'`, `‘`] || (i > 0 && is_word_char(runes[i - 1])) {
		return 0
	}
	close := if r == `'` { `'` } else { `’` }
	mut j := i + 1
	if j + 2 < runes.len && runes[j] == `\\` && runes[j + 2] == close
		&& runes[j + 1] !in [` `, `\t`, `\n`] {
		// An escape sequence.
		j += 2
	} else {
		for j < runes.len && runes[j] != close {
			if is_word_char(runes[j]) || runes[j] in [` `, `\t`, `\r`, `\n`] {
				return 0
			}
			j++
		}
		if j == i + 1 || j >= runes.len {
			return 0
		}
	}
	if j + 1 < runes.len && is_word_char(runes[j + 1]) {
		return 0
	}
	return j + 1
}

fn is_word_char(r rune) bool {
	return utf8.is_letter(r) || utf8.is_number(r)
}

fn is_digit(r rune) bool {
	return r >= `0` && r <= `9`
}

// is_thousands is true when there are exactly three digits at i: the "000" of
// "2,000".
fn is_thousands(runes []rune, i int) bool {
	if i + 3 > runes.len {
		return false
	}
	for j in i .. i + 3 {
		if !is_digit(runes[j]) {
			return false
		}
	}
	return i + 3 == runes.len || !is_digit(runes[i + 3])
}

// is_abbreviation_before is true if text followed by "." is an abbreviation,
// and the "." does not end the sentence. The next word starts at i (after
// spaces).
//
// - A word from the lists ("approx", "e.g") is always an abbreviation.
// - Single letters with a "." between them ("U.S", "T.A") are an abbreviation,
//   unless a word that usually starts a sentence follows ("T.A. But").
// - Parts of one or two letters ("Ph.D", "b.id") are an abbreviation, unless
//   a capitalized word follows ("b.id. The").
// - Other text, such as "1.5", "v1.2" and a file name ("config.toml",
//   ".gitignore"), is not an abbreviation.
fn is_abbreviation_before(text string, runes []rune, i int) bool {
	lower := text.to_lower()
	if lower in abbreviations || lower in joining_abbreviations {
		return true
	}
	if text.starts_with('.') || !text.contains('.') {
		return false
	}
	parts := text.split('.')
	if !parts.all(it.runes().len in [1, 2] && it.runes().all(utf8.is_letter(it))) {
		return false
	}
	if parts.all(it.runes().len == 1) {
		return following_word(runes, i) !in sentence_starts
	}
	return !starts_sentence(runes, i)
}

// following_word is the word after i (after spaces and line breaks).
fn following_word(runes []rune, i int) string {
	mut j := i
	for j < runes.len && runes[j] in [` `, `\t`, `\n`] {
		j++
	}
	mut k := j
	for k < runes.len && is_word_char(runes[k]) {
		k++
	}
	return runes[j..k].string()
}

// is_number_abbreviation is true for the "No." of "No. 1", which a number
// follows (at i, after spaces).
fn is_number_abbreviation(text string, runes []rune, i int) bool {
	if text.to_lower() != 'no' {
		return false
	}
	mut j := i
	for j < runes.len && runes[j] == ` ` {
		j++
	}
	return j > i && j < runes.len && is_digit(runes[j])
}

// list_marker is the length of the list marker at i (and the spaces after
// it), or 0 if there isn't one.
fn list_marker(runes []rune, i int) int {
	mut j := i
	if runes[j] in bullets {
		j++
	} else if runes[j] == `(` {
		j++
		k := marker_label(runes, j)
		if k == j || k >= runes.len || runes[k] != `)` {
			return 0
		}
		j = k + 1
	} else {
		k := marker_label(runes, j)
		if k == j || k >= runes.len || runes[k] !in [`.`, `)`] {
			return 0
		}
		j = k + 1
	}

	if j >= runes.len || runes[j] !in [` `, `\t`] {
		return 0
	}
	for j < runes.len && runes[j] in [` `, `\t`] {
		j++
	}
	return j - i
}

// marker_label is the end of the label of a numbered list marker at i: one to
// three digits ("12") or one letter ("a", or "A" as STE writes work steps).
fn marker_label(runes []rune, i int) int {
	mut j := i
	for j < runes.len && j - i < 3 && is_digit(runes[j]) {
		j++
	}
	if j == i && j < runes.len && ((runes[j] >= `a` && runes[j] <= `z`)
		|| (runes[j] >= `A` && runes[j] <= `Z`)) {
		j++
	}
	return j
}

// Builder collects tokens into sentences and list items, and sentences into
// paragraphs.
struct Builder {
mut:
	paragraphs []Paragraph
	sentences  []Sentence
	// The sentence so far, its list items, and whether the tokens are going
	// into the last item.
	tokens  []Token
	items   []Sentence
	in_item bool
	item    []Token
	// An item has ended with ".", "!" or "?". The list goes on if the next
	// line is an item, or continues the item.
	after_item bool
}

fn (mut b Builder) add(token Token) {
	// After an item's ".", text on the same line or an indented line is
	// another sentence of the item. (A line that isn't indented has already
	// ended the list.) Each sentence of an item is an item of the list.
	if b.after_item {
		b.after_item = false
		b.in_item = true
	}
	if b.in_item {
		b.item << token
	} else {
		b.tokens << token
	}
}

fn (mut b Builder) start_item() {
	b.end_item()
	b.after_item = false
	b.in_item = true
}

fn (mut b Builder) end_item() {
	if b.item.len > 0 {
		b.items << Sentence{
			tokens: b.item
		}
		b.item = []Token{}
	}
}

// end_sentence is at ".", "!" or "?". In a list item, it only ends the item.
fn (mut b Builder) end_sentence() {
	if b.in_item {
		b.end_item()
		b.in_item = false
		b.after_item = true
		return
	}
	b.finish_sentence()
}

// end_list ends the sentence if it has a vertical list, at a line that isn't
// part of it.
fn (mut b Builder) end_list() {
	if b.in_item || b.after_item {
		b.finish_sentence()
	}
}

fn (mut b Builder) finish_sentence() {
	b.end_item()
	b.in_item = false
	b.after_item = false
	if b.tokens.len > 0 || b.items.len > 0 {
		b.sentences << Sentence{
			tokens: b.tokens
			items:  b.items
		}
		b.tokens = []Token{}
		b.items = []Sentence{}
	}
}

fn (mut b Builder) end_paragraph() {
	b.finish_sentence()
	if b.sentences.len > 0 {
		b.paragraphs << Paragraph{
			sentences: b.sentences
		}
		b.sentences = []Sentence{}
	}
}
