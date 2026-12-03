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
//   The language (from the extension of the file) changes how strings are
//   read (see string_end).
//
// Comments have their own formatting, which isn't checked:
//
// - Lines indented by two or more spaces after a blank line, or after a line
//   that ends with ":", are an example (such as code or a table). Indented
//   lines after a list item ("- ...") continue the item.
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
pub struct CodeParser {
pub:
	// language is the extension of the files of the language, such as "v" or
	// "rs". It is empty if the language is not known.
	language string
}

pub fn (p CodeParser) parse(src string) Document {
	return parse_text(p.code_text(src))
}

fn (p CodeParser) code_text(src string) Text {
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
			i = p.string_end(runes, i)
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
	for line in lines {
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

// string_end is the index after the string that starts at i, or i + 1 if the
// string does not end. These are the rules:
//
// - `...` can be on more than one line.
// - "..." and '...' end at the end of the line, so that a "'" that is not a
//   quote (such as a lifetime in Rust) does not hide the comments after it. In
//   V, they can be on more than one line.
// - The code in an interpolation, such as "${f('x')}", is part of the string,
//   with the strings in it. This is "${...}" in V and Dart ("..." and '...'),
//   in Kotlin ("...") and in JavaScript and TypeScript (`...`), and "\(...)"
//   in Swift ("...").
// - A raw string in V and Dart (r'...') has no escapes or interpolations.
fn (p CodeParser) string_end(runes []rune, i int) int {
	quote := runes[i]
	multi_line := quote == `\`` || (p.language in ['v', 'vsh'] && quote in [`"`, `'`])
	raw := p.language in ['v', 'vsh', 'dart'] && i > 0 && runes[i - 1] == `r`
		&& (i < 2 || !is_name_char(runes[i - 2]))
	interpolation := !raw && match p.language {
		'v', 'vsh', 'dart' { quote in [`"`, `'`] }
		'kt', 'kts' { quote == `"` }
		'js', 'jsx', 'mjs', 'ts', 'tsx' { quote == `\`` }
		else { false }
	}

	mut j := i + 1
	for j < runes.len {
		r := runes[j]
		next := if j + 1 < runes.len { runes[j + 1] } else { rune(0) }
		if r == `\\` && !raw {
			if p.language == 'swift' && quote == `"` && next == `(` {
				j = p.interpolation_end(runes, j + 1, multi_line) or { return i + 1 }
				continue
			}
			j += 2
			continue
		}
		if r == `$` && next == `{` && interpolation {
			j = p.interpolation_end(runes, j + 1, multi_line) or { return i + 1 }
			continue
		}
		if r == quote {
			return j + 1
		}
		if r == `\n` && !multi_line {
			return i + 1
		}
		j++
	}
	return i + 1
}

// interpolation_end is the index after the code in an interpolation, from the
// "{" or "(" at i to the bracket that closes it. The brackets and strings in
// the code are skipped. It is none if the code does not end, or if the code is
// on more than one line and multi_line is false.
fn (p CodeParser) interpolation_end(runes []rune, i int, multi_line bool) ?int {
	open := runes[i]
	close := if open == `(` { `)` } else { `}` }
	mut depth := 0
	mut j := i
	for j < runes.len {
		r := runes[j]
		if r == `\n` && !multi_line {
			return none
		}
		if r in [`"`, `'`, `\``] {
			end := p.string_end(runes, j)
			if end == j + 1 {
				return none
			}
			j = end
			continue
		}
		if r == open {
			depth++
		} else if r == close {
			depth--
			if depth == 0 {
				return j + 1
			}
		}
		j++
	}
	return none
}

// is_name_char is true if r can be in a name, such as "x_1".
fn is_name_char(r rune) bool {
	return r == `_` || (r >= `a` && r <= `z`) || (r >= `A` && r <= `Z`) || (r >= `0` && r <= `9`)
}
