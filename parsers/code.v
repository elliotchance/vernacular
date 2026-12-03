module parsers

import document { Document }

// CodeParser reads the comments in source code, such as V, C, Go or
// JavaScript, and nothing else. Comments are "//" to the end of the line, and
// "/*" to "*/":
//
// - "//" comments on lines after each other are one comment. A line with only
//   "//" separates paragraphs, as a blank line does in plain text.
// - A "//" comment after code on its line is a comment of its own.
// - In a "/* */" comment, a "*" at the start of each line is removed.
// - "//" and "/*" in strings ("...", '...' and `...`) don't start comments.
//
// Comments have their own formatting, which isn't checked:
//
// - Lines indented by two or more spaces after a blank line, or after a line
//   that ends with ":", are an example (such as code or a table). Indented
//   lines after a list item ("- ...") continue the item.
// - Each cell of a table of reStructuredText is a paragraph of its own, as
//   in rst.v. The table comes after a blank line, or after a line that ends
//   with ":". It's a simple table ("===== =====", the rows, then "=====
//   ====="), or a grid table ("+-----+-----+", then "|").
// - A line with "::=" is a grammar rule, with its indented lines.
// - A line that starts with a citation of a standard ("ISO/IEC 9075-2:2023,
//   ...", "RFC 3986") is the title of a part of another document.
// - `code` and <names> (as in a grammar, or HTML) are quoted text, like a
//   label. URLs are removed.
// - A comment that starts with the name of what it documents, as in Go and V
//   ("close closes the file."), has that name as quoted text, so it isn't read
//   as an instruction ("Close the file."). The name is the one that the line
//   of code after the comment declares (see declaration.v).
//
// Each comment is read as plain text, with each word at its place in the
// file.
pub struct CodeParser {}

pub fn (p CodeParser) parse(src string) Document {
	return parse_text(code_text(src))
}

fn code_text(src string) Text {
	runes := src.runes()
	input := plain_text(src)
	src_lines := src.split('\n')
	mut t := Text{}
	// The lines of the "//" comment so far, the line of its last line, and
	// whether it's after code.
	mut comment := []Text{}
	mut last_comment_line := -1
	mut last_was_trailing := false
	// Whether there's code on the line before i.
	mut code_on_line := false
	mut i := 0
	for i < runes.len {
		r := runes[i]
		next := if i + 1 < runes.len { runes[i + 1] } else { rune(0) }
		line := input.lines[i]

		if r == `\n` {
			code_on_line = false
			i++
			continue
		}

		if r == `/` && next == `/` {
			trailing := code_on_line
			if trailing || last_was_trailing || line != last_comment_line + 1 {
				add_comment(mut t, comment, line_comment_names(src_lines, last_comment_line,
					last_was_trailing))
				comment = []Text{}
			}
			last_comment_line = line
			last_was_trailing = trailing

			// "///" and "//!" doc comments.
			mut j := i + 2
			for j < runes.len && runes[j] in [`/`, `!`] {
				j++
			}
			mut span := Text{}
			for j < runes.len && runes[j] != `\n` {
				span.add(runes[j], line, input.cols[j])
				j++
			}
			comment << span
			i = j
			continue
		}

		if r == `/` && next == `*` {
			add_comment(mut t, comment, line_comment_names(src_lines, last_comment_line,
				last_was_trailing))
			comment = []Text{}
			block_is_trailing := code_on_line
			last_comment_line = -1
			mut lines := []Text{}
			mut span := Text{}
			mut j := i + 2
			// "/**" is like the start of a line.
			mut line_start := true
			for j < runes.len && !(runes[j] == `*` && j + 1 < runes.len && runes[j + 1] == `/`) {
				c := runes[j]
				if c == `\n` {
					lines << span
					span = Text{}
					line_start = true
				} else if line_start && c in [` `, `\t`] {
					// The indentation before the "*".
				} else if line_start && c == `*` {
					// The "*" at the start of a line of the comment.
					line_start = false
				} else {
					line_start = false
					span.add(c, input.lines[j], input.cols[j])
				}
				j++
			}
			lines << span
			// The code after "*/" on its line ("/** ... */ int count;"), or on
			// the next line.
			mut declared := []string{}
			if !block_is_trailing && j < runes.len {
				mut k := j + 2
				for k < runes.len && runes[k] != `\n` {
					k++
				}
				after := if j + 2 <= k { runes[j + 2..k].string() } else { '' }
				declared = if after.trim_space() != '' {
					declared_names(after)
				} else {
					declaration_after(src_lines, input.lines[j])
				}
			}
			add_comment(mut t, lines, declared)
			i = j + 2
			code_on_line = true
			continue
		}

		if r in [`"`, `'`, `\``] {
			i = string_end(runes, i)
			code_on_line = true
			continue
		}

		if r !in [` `, `\t`, `\r`] {
			code_on_line = true
		}
		i++
	}
	add_comment(mut t, comment, line_comment_names(src_lines, last_comment_line, last_was_trailing))
	return t
}

// line_comment_names is the names that the code after a "//" comment declares
// (see declaration_after), or none for a comment after code on its line.
fn line_comment_names(src_lines []string, last_line int, trailing bool) []string {
	if trailing || last_line < 1 {
		return []
	}
	return declaration_after(src_lines, last_line)
}

// add_comment adds the lines of a comment (each without "//"), without its
// examples, grammar rules and citations, as a paragraph, or paragraphs.
// declared is the names that the code after it declares: if the comment starts with one of them,
// it's quoted (see quote_declared_name).
fn add_comment(mut t Text, lines []Text, declared []string) {
	if lines.len == 0 {
		return
	}
	t.end_block()
	mut previous_blank := true
	mut previous_colon := false
	mut in_example := false
	mut in_item := false
	// The citation on the line before goes on to this line ("... General
	// Rules, 2" and "and 3.a: ...").
	mut in_citation := false
	// Only the first line of text can start with the name.
	mut first_text := true
	mut idx := 0
	for idx < lines.len {
		line := lines[idx]
		idx++
		// The space after "//".
		start := if line.runes.len > 0 && line.runes[0] == ` ` { 1 } else { 0 }
		indent := first_non_space(line.runes, start) - start
		content := line.runes[start + indent..].string().trim_right(' \t\r')
		if content == '' {
			t.end_block()
			previous_blank, previous_colon, in_example, in_item = true, false, false, false
			in_citation = false
			continue
		}
		mut from := start + indent
		if in_citation {
			in_citation = false
			if is_citation_continuation(content) {
				// The text after the citation, if there is any.
				colon := content.index(': ') or {
					in_citation = !content.ends_with(':')
					continue
				}
				from += content[..colon + 2].runes().len
			}
		}

		if indent >= 2 && (in_example || ((previous_blank || previous_colon) && !in_item)) {
			// The text after an example is a paragraph of its own.
			t.end_block()
			in_example = true
			continue
		}
		in_example = false
		if content.contains('::=') {
			// A grammar rule, and the indented lines after it.
			t.end_block()
			in_example = true
			continue
		}
		if previous_blank || previous_colon {
			if end := comment_table(mut t, lines, idx - 1) {
				idx = end
				previous_blank, previous_colon, in_item, first_text = false, false, false, false
				continue
			}
		}
		if indent == 0 && is_citation(content) {
			previous_blank = false
			previous_colon = false
			// "ISO/IEC ..., 1.a-c: the StatementHandle ..." has text after the
			// citation.
			if colon := content.index(': ') {
				from += content[..colon + 2].runes().len
			} else {
				in_citation = !content.ends_with(':')
				continue
			}
		}

		is_item := indent == 0 && list_item_marker(content.runes()) != none
		if is_item && previous_blank {
			// A list after "...:" and a blank line belongs to its sentence.
			t.join_list()
		}
		in_item = is_item || (in_item && indent >= 2)
		for k in start .. start + indent {
			t.add(` `, line.lines[k], line.cols[k])
		}
		if first_text {
			first_text = false
			from = quote_declared_name(mut t, line, from, declared)
		}
		comment_inline(mut t, line, from)
		t.newline()
		previous_blank = false
		previous_colon = content.ends_with(':')
	}
	t.end_block()
}

// comment_table adds each cell of the table that starts at lines[i] as a
// paragraph, and is the index of the line after it. The tables are those of
// reStructuredText: a simple table ("===== =====", the rows, and a line of
// "=" at the end), or a grid table ("+-----+-----+", then "|"). It's none if
// lines[i] doesn't start a table.
fn comment_table(mut t Text, lines []Text, i int) ?int {
	mut table := []RstLine{}
	for line in lines[i..] {
		start := if line.runes.len > 0 && line.runes[0] == ` ` { 1 } else { 0 }
		if start >= line.runes.len {
			table << RstLine{}
			continue
		}
		table << RstLine{
			number: line.lines[start]
			col:    line.cols[start]
			text:   line.runes[start..]
		}
	}
	first := table[0].str().trim_space()
	mut cells := []Text{}
	mut end := 0
	if is_simple_table_border(first) {
		// The table must end with a border.
		if !table[1..].any(is_simple_table_border(it.str())) {
			return none
		}
		cells, end = simple_table_cells(table, 0)
	} else if is_grid_table_border(first) && table.len > 1
		&& table[1].str().trim_space().starts_with('|') {
		cells, end = grid_table_cells(table, 0)
	} else {
		return none
	}
	for cell in cells {
		t.end_block()
		comment_inline(mut t, cell, 0)
	}
	t.end_block()
	return i + end
}

// is_grid_table_border is true for a line of a grid table between its rows,
// such as "+-----+=====+".
fn is_grid_table_border(s string) bool {
	return s.len >= 3 && s.starts_with('+') && s.ends_with('+') && s.trim('+-=') == ''
}

// comment_inline adds the line from i, with `code` and <names> as quoted text,
// and without URLs. In "...", they're already quoted.
fn comment_inline(mut t Text, line Text, i int) {
	runes := line.runes
	mut j := i
	mut in_quotes := false
	for j < runes.len {
		r := runes[j]
		if r == `"` {
			in_quotes = !in_quotes
		}
		mut close := rune(0)
		if in_quotes {
		} else if r == `\`` {
			close = `\``
		} else if r == `<` && j + 1 < runes.len && is_ascii_letter(runes[j + 1]) {
			close = `>`
		}
		if close != 0 {
			if end := find_runes(runes, j + 1, close.str()) {
				inner := runes[j + 1..end]
				if !inner.contains(`<`) && inner.len < 80 {
					t.add(`"`, line.lines[j], line.cols[j])
					for k in j + 1 .. end {
						t.add(runes[k], line.lines[k], line.cols[k])
					}
					t.add(`"`, line.lines[end], line.cols[end])
					j = end + 1
					continue
				}
			}
		}

		if is_url_start(runes, j, runes.len) && (j == i || runes[j - 1] in [` `, `(`]) {
			mut end := j
			for end < runes.len && runes[end] !in [` `, `\t`, `>`] {
				end++
			}
			for end > j && runes[end - 1] in [`.`, `,`, `;`, `:`, `)`, `!`, `?`] {
				end--
			}
			j = end
			continue
		}

		t.add(r, line.lines[j], line.cols[j])
		j++
	}
}

// is_citation_continuation is true for the rest of a citation on the next
// line: "and 3.a: ...", "3.e and 3.g".
fn is_citation_continuation(s string) bool {
	return s.starts_with('and ') || s.starts_with('or ') || (s.len > 0 && s[0].is_digit())
}

// is_citation is true for a line that starts with a citation of a standard:
// an abbreviation in uppercase and then a number ("ISO/IEC 9075-2:2023, ...",
// "RFC 3986", "IEEE 754").
fn is_citation(s string) bool {
	words := s.split(' ')
	if words.len < 2 || words[0].len < 2 || words[1].len == 0 || !words[1][0].is_digit() {
		return false
	}
	return words[0].bytes().all(it.is_capital() || it in [`/`, `-`])
}

// string_end is the index after the string that starts at i. "..." and '...'
// end at the end of the line, so that a "'" that isn't a quote (such as a
// lifetime in Rust) doesn't hide the comments after it. `...` can be on more
// than one line.
fn string_end(runes []rune, i int) int {
	quote := runes[i]
	mut j := i + 1
	for j < runes.len {
		if runes[j] == `\\` {
			j += 2
			continue
		}
		if runes[j] == quote {
			return j + 1
		}
		if runes[j] == `\n` && quote != `\`` {
			return i + 1
		}
		j++
	}
	return i + 1
}
