module parsers

// Text is the text that the text parser reads, with the position of each
// character in the input. The Markdown and HTML parsers make one from their
// input without its markup, so that problems are at the right place in the
// input.
struct Text {
mut:
	runes []rune
	lines []int
	cols  []int
}

// plain_text is src, with each character at its own position.
fn plain_text(src string) Text {
	mut t := Text{}
	mut line := 1
	mut col := 1
	for r in src.runes() {
		t.add(r, line, col)
		if r == `\n` {
			line++
			col = 1
		} else {
			col++
		}
	}
	return t
}

fn (mut t Text) add(r rune, line int, col int) {
	t.runes << r
	t.lines << line
	t.cols << col
}

// newline adds a line break, which doesn't come from the input.
fn (mut t Text) newline() {
	line := if t.lines.len > 0 { t.lines.last() } else { 1 }
	t.add(`\n`, line, 0)
}

// end_block adds a blank line, so that the text before it is a paragraph of
// its own (or a sentence, if it doesn't end with a full stop).
fn (mut t Text) end_block() {
	if t.runes.len == 0 || t.ends_with_blank_line() {
		return
	}
	if t.runes.last() != `\n` {
		t.newline()
	}
	t.newline()
}

// ends_with_blank_line is true if the text ends with a blank line, and maybe
// spaces after it.
fn (t Text) ends_with_blank_line() bool {
	mut newlines := 0
	for i := t.runes.len - 1; i >= 0 && t.runes[i] in [` `, `\t`, `\n`]; i-- {
		if t.runes[i] == `\n` {
			newlines++
		}
	}
	return newlines >= 2
}

// start_line adds a line break, unless the text is at the start of a line
// (maybe after spaces).
fn (mut t Text) start_line() {
	for i := t.runes.len - 1; i >= 0; i-- {
		if t.runes[i] == `\n` {
			return
		}
		if t.runes[i] !in [` `, `\t`] {
			t.newline()
			return
		}
	}
}

// last_char is the last character that isn't a space or line break, or 0.
fn (t Text) last_char() rune {
	for i := t.runes.len - 1; i >= 0; i-- {
		if t.runes[i] !in [` `, `\t`, `\n`, `\r`] {
			return t.runes[i]
		}
	}
	return 0
}

// join_list removes a blank line at the end, so that a vertical list after it
// belongs to the sentence before it ("Do these steps:"), as in plain text.
fn (mut t Text) join_list() {
	if !t.ends_with_blank_line() || t.last_char() != `:` {
		return
	}
	for i := t.runes.len - 1; i >= 0; i-- {
		if t.runes[i] == `\n` {
			t.runes.delete(i)
			t.lines.delete(i)
			t.cols.delete(i)
			return
		}
	}
}
