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
// Each comment is read as plain text, with each word at its place in the
// file.
pub struct CodeParser {}

pub fn (p CodeParser) parse(src string) Document {
	return parse_text(code_text(src))
}

fn code_text(src string) Text {
	runes := src.runes()
	input := plain_text(src)
	mut t := Text{}
	// The line of the last "//" comment, and whether it was after code.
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
				t.end_block()
			}
			last_comment_line = line
			last_was_trailing = trailing

			// "///" and "//!" doc comments.
			mut j := i + 2
			for j < runes.len && runes[j] in [`/`, `!`] {
				j++
			}
			for j < runes.len && runes[j] != `\n` {
				t.add(runes[j], line, input.cols[j])
				j++
			}
			t.add(`\n`, line, input.cols[j - 1] + 1)
			i = j
			continue
		}

		if r == `/` && next == `*` {
			t.end_block()
			mut j := i + 2
			// "/**" is like the start of a line.
			mut line_start := true
			for j < runes.len && !(runes[j] == `*` && j + 1 < runes.len && runes[j + 1] == `/`) {
				c := runes[j]
				if c == `\n` {
					line_start = true
				} else if line_start && c in [` `, `\t`] {
					j++
					continue
				} else if line_start && c == `*` {
					// The "*" at the start of a line of the comment.
					line_start = false
					j++
					continue
				} else {
					line_start = false
				}
				t.add(c, input.lines[j], input.cols[j])
				j++
			}
			t.end_block()
			last_comment_line = -1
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
	return t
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
