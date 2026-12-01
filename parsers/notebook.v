module parsers

import document { Document }

// NotebookParser reads a Jupyter notebook (.ipynb), which is JSON:
//
// - A Markdown cell is read as Markdown.
// - A code cell is read as code: only its comments (and docstrings) are
//   checked, in the notebook's language (Python, unless its metadata says
//   otherwise).
// - Raw cells and outputs aren't checked.
//
// Each cell is a paragraph (or paragraphs) of its own, and each word is at
// its place in the .ipynb file, so a problem in "it\'s" points at the right
// column of the JSON string.
pub struct NotebookParser {}

pub fn (p NotebookParser) parse(src string) Document {
	return parse_text(notebook_text(src))
}

struct Cell {
	kind string
	// The source of the cell, with the position of each character in the
	// file.
	source Text
}

fn notebook_text(src string) Text {
	mut r := JsonReader{
		input: plain_text(src)
	}
	mut cells := []Cell{}
	mut language := 'python'
	if r.enter(`{`) {
		for r.more(`}`) {
			key := r.key()
			match key {
				'cells' {
					if r.enter(`[`) {
						for r.more(`]`) {
							cells << r.cell()
						}
					}
				}
				'metadata' {
					if r.enter(`{`) {
						for r.more(`}`) {
							meta := r.key()
							name := match meta {
								'kernelspec' { 'language' }
								'language_info' { 'name' }
								else { '' }
							}

							if name == '' || !r.enter(`{`) {
								r.skip()
								continue
							}
							for r.more(`}`) {
								if r.key() == name {
									language = r.string().runes.string().to_lower()
								} else {
									r.skip()
								}
							}
						}
					}
				}
				else {
					r.skip()
				}
			}
		}
	}

	syntax := notebook_syntax(language)
	mut t := Text{}
	for cell in cells {
		t.end_block()
		match cell.kind {
			'markdown' { t.append(markdown_lines(md_lines(cell.source))) }
			'code' { t.append(code_text(cell.source, syntax)) }
			else {}
		}

		t.end_block()
	}
	return t
}

// notebook_syntax is the comment syntax of a notebook's language.
fn notebook_syntax(language string) CommentSyntax {
	ext := match language {
		'python', 'python3' { 'py' }
		'julia' { 'jl' }
		'r' { 'r' }
		'bash', 'sh', 'shell' { 'sh' }
		'ruby' { 'rb' }
		'sql' { 'sql' }
		'javascript' { 'js' }
		'typescript' { 'ts' }
		'scala' { 'scala' }
		'rust' { 'rs' }
		'go' { 'go' }
		'c++', 'cpp' { 'cpp' }
		'java' { 'java' }
		'kotlin' { 'kt' }
		'haskell' { 'hs' }
		'lua' { 'lua' }
		else { 'py' }
	}

	return syntax_for('cell.${ext}') or { python_syntax }
}

// md_lines is the lines of a cell's Markdown.
fn md_lines(source Text) []MdLine {
	mut lines := []MdLine{}
	mut line := Text{}
	mut number := 1
	for k, r in source.runes {
		if r == `\n` {
			lines << MdLine{
				text:   line
				number: source.lines[k]
			}
			line = Text{}
			continue
		}
		line.add(r, source.lines[k], source.cols[k])
		number = source.lines[k]
	}
	lines << MdLine{
		text:   line
		number: number
	}
	return lines
}

// append adds the text of other to t.
fn (mut t Text) append(other Text) {
	t.runes << other.runes
	t.lines << other.lines
	t.cols << other.cols
}

// JsonReader reads JSON, keeping the position in the input of each character
// of its strings.
struct JsonReader {
	input Text
mut:
	i int
}

fn (mut r JsonReader) skip_spaces() {
	for r.i < r.input.runes.len && r.input.runes[r.i] in [` `, `\t`, `\n`, `\r`] {
		r.i++
	}
}

fn (r JsonReader) peek() rune {
	return if r.i < r.input.runes.len { r.input.runes[r.i] } else { 0 }
}

// enter reads the "{" or "[" that starts an object or array, or skips a
// value that isn't one.
fn (mut r JsonReader) enter(open rune) bool {
	r.skip_spaces()
	if r.peek() != open {
		r.skip()
		return false
	}
	r.i++
	return true
}

// more is true if the object or array has another key or value, and reads
// the "}" or "]" at its end.
fn (mut r JsonReader) more(close rune) bool {
	r.skip_spaces()
	if r.peek() == `,` {
		r.i++
		r.skip_spaces()
	}
	if r.peek() == close {
		r.i++
		return false
	}
	return r.peek() != 0
}

// key reads a key of an object, and the ":" after it.
fn (mut r JsonReader) key() string {
	key := r.string().runes.string()
	r.skip_spaces()
	if r.peek() == `:` {
		r.i++
	}
	return key
}

// string reads a string, with the position of each of its characters (an
// escape is at its "\").
fn (mut r JsonReader) string() Text {
	mut s := Text{}
	r.skip_spaces()
	if r.peek() != `"` {
		r.skip()
		return s
	}
	r.i++
	runes := r.input.runes
	for r.i < runes.len && runes[r.i] != `"` {
		line, col := r.input.lines[r.i], r.input.cols[r.i]
		if runes[r.i] != `\\` || r.i + 1 >= runes.len {
			s.add(runes[r.i], line, col)
			r.i++
			continue
		}
		e := runes[r.i + 1]
		r.i += 2
		match e {
			`n` {
				s.add(`\n`, line, col)
			}
			`t` {
				s.add(`\t`, line, col)
			}
			`r`, `b`, `f` {}
			`u` {
				mut code := u32(0)
				for _ in 0 .. 4 {
					if r.i < runes.len {
						code = code * 16 + u32(hex_value(runes[r.i]))
						r.i++
					}
				}
				// A surrogate pair is one character.
				if code >= 0xd800 && code < 0xdc00 && r.i + 5 < runes.len && runes[r.i] == `\\`
					&& runes[r.i + 1] == `u` {
					mut low := u32(0)
					for k in 0 .. 4 {
						low = low * 16 + u32(hex_value(runes[r.i + 2 + k]))
					}
					r.i += 6
					code = 0x10000 + ((code - 0xd800) << 10) + (low - 0xdc00)
				}
				s.add(rune(code), line, col)
			}
			else {
				s.add(e, line, col)
			}
		}
	}
	r.i++
	return s
}

fn hex_value(r rune) int {
	return match true {
		r >= `0` && r <= `9` { int(r - `0`) }
		r >= `a` && r <= `f` { int(r - `a`) + 10 }
		r >= `A` && r <= `F` { int(r - `A`) + 10 }
		else { 0 }
	}
}

// skip reads any value and ignores it.
fn (mut r JsonReader) skip() {
	r.skip_spaces()
	match r.peek() {
		`{` {
			r.i++
			for r.more(`}`) {
				r.key()
				r.skip()
			}
		}
		`[` {
			r.i++
			for r.more(`]`) {
				r.skip()
			}
		}
		`"` {
			r.string()
		}
		0 {}
		else {
			for r.i < r.input.runes.len && r.input.runes[r.i] !in [`,`, `}`, `]`, ` `, `\n`] {
				r.i++
			}
		}
	}
}

// cell reads a cell: its type and its source, which is a string or an array
// of strings (one for each line).
fn (mut r JsonReader) cell() Cell {
	mut kind := ''
	mut source := Text{}
	if r.enter(`{`) {
		for r.more(`}`) {
			match r.key() {
				'cell_type' {
					kind = r.string().runes.string()
				}
				'source' {
					r.skip_spaces()
					if r.peek() == `[` {
						r.i++
						for r.more(`]`) {
							source.append(r.string())
						}
					} else {
						source = r.string()
					}
				}
				else {
					r.skip()
				}
			}
		}
	}
	return Cell{
		kind:   kind
		source: source
	}
}
