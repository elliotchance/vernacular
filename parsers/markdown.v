module parsers

import document { Document }

// MarkdownParser reads Markdown (CommonMark and GitHub's tables). It removes
// the markup and reads the rest as plain text, with each word at its place in
// the input:
//
// - Headings, table cells and block quotes are paragraphs of their own.
// - List items are items of a vertical list. A list after a paragraph that
//   ends with ":" belongs to its last sentence, even after a blank line.
// - Code blocks, front matter, HTML comments, images and URLs aren't checked.
// - Inline code is quoted text, like a label: `ON`.
// - Links are their text. Emphasis, HTML tags and escapes are removed, and
//   HTML entities are their characters.
pub struct MarkdownParser {}

pub fn (p MarkdownParser) parse(src string) Document {
	return parse_text(markdown_text(src))
}

// MdLine is a line of Markdown, with the position of each character, and its
// line number for the line break after it.
struct MdLine {
	text   Text
	number int
}

fn markdown_text(src string) Text {
	mut lines := []MdLine{}
	for i, line in src.split_into_lines() {
		mut text := Text{}
		for j, r in line.runes() {
			text.add(r, i + 1, j + 1)
		}
		lines << MdLine{
			text:   text
			number: i + 1
		}
	}
	return markdown_lines(lines)
}

// markdown_lines reads Markdown that is lines with the position of each
// character, such as the source of a cell of a Jupyter notebook.
fn markdown_lines(md []MdLine) Text {
	lines := md.map(it.text.runes.string())
	mut t := Text{}
	mut i := 0
	if lines.len > 0 && lines[0].trim_space() == '---' {
		for j in 1 .. lines.len {
			if lines[j].trim_space() in ['---', '...'] {
				i = j + 1
				break
			}
		}
	}

	mut fence := ''
	mut in_comment := false
	mut in_list := false
	mut in_table := false
	mut previous_blank := true
	for i < lines.len {
		line := md[i].text
		number := md[i].number
		runes := line.runes
		next := if i + 1 < lines.len { lines[i + 1] } else { '' }
		i++

		start := first_non_space(runes, 0)
		indent := start
		content := runes[start..].string()

		if fence != '' {
			if content.starts_with(fence) && content.trim_right(fence[..1]).trim_space() == '' {
				fence = ''
			}
			continue
		}
		if in_comment {
			if content.contains('-->') {
				in_comment = false
			}
			continue
		}
		if content.starts_with('```') || content.starts_with('~~~') {
			fence = content[..3]
			t.end_block()
			continue
		}
		if content.starts_with('<!--') && !content.contains('-->') {
			in_comment = true
			continue
		}
		if content == '' {
			t.end_block()
			previous_blank = true
			in_table = false
			continue
		}
		if indent >= 4 && previous_blank && !in_list {
			// An indented code block.
			continue
		}
		previous_blank = false

		// Block quotes: ">" is like a space.
		mut k := start
		for k < runes.len && runes[k] == `>` {
			k = first_non_space(runes, k + 1)
		}
		rest := runes[k..].string()

		if is_thematic_break(rest) || is_setext_underline(rest) {
			t.end_block()
			in_list = false
			continue
		}
		if is_link_definition(rest) {
			continue
		}

		if in_table || (rest.contains('|') && is_table_separator(next)) {
			if !in_table {
				t.end_block()
			}
			in_table = true
			if !is_table_separator(rest) {
				for cell in table_cells(runes, k) {
					markdown_inline(mut t, line, cell[0], cell[1])
					t.end_block()
				}
			}
			continue
		}

		if heading := atx_heading(runes, k) {
			t.end_block()
			markdown_inline(mut t, line, heading[0], heading[1])
			t.end_block()
			in_list = false
			continue
		}

		if marker := markdown_list_marker(runes, k) {
			if !in_list {
				t.join_list()
			}
			in_list = true
			t.start_line()
			for j in 0 .. k {
				t.add(` `, line.lines[j], line.cols[j])
			}
			// The text parser has no "+" bullet.
			r := if runes[k] == `+` { `-` } else { runes[k] }
			t.add(r, line.lines[k], line.cols[k])
			for j in k + 1 .. marker {
				t.add(runes[j], line.lines[j], line.cols[j])
			}
			markdown_inline(mut t, line, marker, runes.len)
			t.add(`\n`, number, end_col(line))
			continue
		}

		if in_list && indent == 0 && t.ends_with_blank_line() {
			in_list = false
		}
		for j in 0 .. k {
			t.add(` `, line.lines[j], line.cols[j])
		}
		markdown_inline(mut t, line, k, runes.len)
		t.add(`\n`, number, end_col(line))
	}
	return t
}

// end_col is the column after the last character of a line.
fn end_col(line Text) int {
	return if line.cols.len > 0 { line.cols.last() + 1 } else { 1 }
}

// markdown_inline adds line[from..to] without inline markup.
fn markdown_inline(mut t Text, line Text, from int, to int) {
	runes := line.runes
	mut i := from
	for i < to {
		r := runes[i]
		next := if i + 1 < to { runes[i + 1] } else { rune(0) }

		if r == `\\` {
			if next != 0 && is_ascii_punctuation(next) {
				t.add(next, line.lines[i + 1], line.cols[i + 1])
			}
			i += 2
			continue
		}

		if r == `\`` {
			mut n := 1
			for i + n < to && runes[i + n] == `\`` {
				n++
			}
			ticks := '`'.repeat(n)
			if close := find_runes(runes[..to], i + n, ticks) {
				t.add(`"`, line.lines[i], line.cols[i])
				for j in i + n .. close {
					t.add(runes[j], line.lines[j], line.cols[j])
				}
				t.add(`"`, line.lines[close], line.cols[close])
				i = close + n
			} else {
				i += n
			}
			continue
		}

		if r == `!` && next == `[` {
			if link := markdown_link(runes, i + 1, to) {
				i = link.end
				continue
			}
		}
		if r == `[` {
			if link := markdown_link(runes, i, to) {
				if !link.is_footnote {
					markdown_inline(mut t, line, i + 1, link.text_end)
				}
				i = link.end
				continue
			}
		}

		if r == `<` {
			if end := autolink_end(runes, i, to) {
				i = end
				continue
			}
			if tag := tag_at(runes[..to], i) {
				i = tag.end
				continue
			}
		}

		if r == `&` {
			c, n := entity(runes[..to], i)
			if n > 0 {
				t.add(c, line.lines[i], line.cols[i])
				i += n
				continue
			}
		}

		if r == `*` || r == `~` {
			i++
			continue
		}
		if r == `_` {
			before := if i > from { runes[i - 1] } else { rune(0) }
			if !is_word_char(before) || !is_word_char(next) {
				i++
				continue
			}
		}

		if is_url_start(runes, i, to) && (i == from || runes[i - 1] in [` `, `(`]) {
			mut end := i
			for end < to && runes[end] != ` ` {
				end++
			}
			// Punctuation at the end is the sentence's: "See example.com."
			for end > i && runes[end - 1] in [`.`, `,`, `;`, `:`, `)`, `!`, `?`] {
				end--
			}
			i = end
			continue
		}

		t.add(r, line.lines[i], line.cols[i])
		i++
	}
}

struct MarkdownLink {
	// The index of the "]" after the link's text.
	text_end int
	// The index after the link.
	end int
	// "[^1]"
	is_footnote bool
}

// markdown_link is the link at i ("[text](url)", "[text][name]" or a footnote
// "[^1]"), if there is one.
fn markdown_link(runes []rune, i int, to int) ?MarkdownLink {
	mut depth := 0
	mut j := i
	for j < to {
		if runes[j] == `[` {
			depth++
		} else if runes[j] == `]` {
			depth--
			if depth == 0 {
				break
			}
		}
		j++
	}
	if j >= to {
		return none
	}
	if i + 1 < to && runes[i + 1] == `^` {
		return MarkdownLink{
			text_end:    j
			end:         j + 1
			is_footnote: true
		}
	}
	if j + 1 < to && runes[j + 1] in [`(`, `[`] {
		close := if runes[j + 1] == `(` { `)` } else { `]` }
		mut k := j + 2
		mut parens := 0
		for k < to {
			if runes[k] == `(` {
				parens++
			} else if runes[k] == close && parens == 0 {
				return MarkdownLink{
					text_end: j
					end:      k + 1
				}
			} else if runes[k] == `)` {
				parens--
			}
			k++
		}
	}
	return none
}

// autolink_end is the index after "<https://...>" or "<name@host>" at i.
fn autolink_end(runes []rune, i int, to int) ?int {
	mut j := i + 1
	for j < to && runes[j] != `>` {
		if runes[j] in [` `, `<`] {
			return none
		}
		j++
	}
	if j >= to {
		return none
	}
	inner := runes[i + 1..j].string()
	if inner.contains('://') || (inner.contains('@') && !inner.starts_with('@')) {
		return j + 1
	}
	return none
}

// is_link_definition is true for "[name]: https://...".
fn is_link_definition(s string) bool {
	if !s.starts_with('[') {
		return false
	}
	end := s.index(']:') or { return false }
	return end > 1
}

fn is_url_start(runes []rune, i int, to int) bool {
	rest := runes[i..to].string()
	return rest.starts_with('http://') || rest.starts_with('https://') || rest.starts_with('www.')
}

fn first_non_space(runes []rune, i int) int {
	mut j := i
	for j < runes.len && runes[j] in [` `, `\t`] {
		j++
	}
	return j
}

fn is_ascii_punctuation(r rune) bool {
	return r < 128 && !is_ascii_letter(r) && !is_digit(r) && r > ` `
}

// is_thematic_break is true for "---", "***", "___" and "- - -".
fn is_thematic_break(s string) bool {
	compact := s.replace(' ', '').replace('\t', '')
	return compact.len >= 3 && (compact.trim_right('-') == '' || compact.trim_right('*') == ''
		|| compact.trim_right('_') == '')
}

// is_setext_underline is true for "===", under a heading. "---" is also a
// thematic break.
fn is_setext_underline(s string) bool {
	trimmed := s.trim_space()
	return trimmed.len > 0 && trimmed.trim_right('=') == ''
}

// is_table_separator is true for "|---|:---:|".
fn is_table_separator(s string) bool {
	trimmed := s.trim_space()
	return trimmed.contains('-') && trimmed.contains('|') && trimmed.trim('|-: ') == ''
}

// table_cells is the [start, end] of each cell in a table row that starts at
// i, without the "|" between them.
fn table_cells(runes []rune, i int) [][]int {
	mut cells := [][]int{}
	mut start := i
	if start < runes.len && runes[start] == `|` {
		start++
	}
	mut j := start
	mut in_code := false
	for j <= runes.len {
		if j == runes.len || (runes[j] == `|` && !in_code && (j == 0 || runes[j - 1] != `\\`)) {
			if j > start && runes[start..j].string().trim_space() != '' {
				cells << [start, j]
			}
			start = j + 1
		} else if runes[j] == `\`` {
			in_code = !in_code
		}
		j++
	}
	return cells
}

// atx_heading is the [start, end] of the text of a heading ("# Title") at i.
fn atx_heading(runes []rune, i int) ?[]int {
	mut j := i
	for j < runes.len && runes[j] == `#` {
		j++
	}
	level := j - i
	if level == 0 || level > 6 || (j < runes.len && runes[j] !in [` `, `\t`]) {
		return none
	}
	mut end := runes.len
	// A closing sequence of "#".
	for end > j && runes[end - 1] in [` `, `#`] {
		end--
	}
	return [first_non_space(runes, j), end]
}

// markdown_list_marker is the index after the marker of a list item at i
// ("- ", "1. ", "1) "), if there is one.
fn markdown_list_marker(runes []rune, i int) ?int {
	if i >= runes.len {
		return none
	}
	mut j := i
	if runes[j] in [`-`, `*`, `+`] {
		j++
	} else {
		for j < runes.len && j - i < 9 && is_digit(runes[j]) {
			j++
		}
		if j == i || j >= runes.len || runes[j] !in [`.`, `)`] {
			return none
		}
		j++
	}
	if j < runes.len && runes[j] !in [` `, `\t`] {
		return none
	}
	return first_non_space(runes, j)
}
