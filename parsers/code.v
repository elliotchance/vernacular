module parsers

import document { Document }

// CodeParser reads the comments in source code, and nothing else. Each
// language has its comment syntax (see CommentSyntax): "//" and "/* */" (V, C,
// Go, JavaScript, ...), "#" (Python, shell, Ruby, YAML, ...) or "--" (SQL, Lua,
// Haskell).
//
// - Line comments on lines after each other are one comment. A line with only
//   the comment marker separates paragraphs, as a blank line does in plain
//   text.
// - A comment after code on its line is a comment of its own.
// - In a "/* */" comment, a "*" at the start of each line is removed.
// - Comment markers in strings don't start comments. The language changes how
//   strings are read (see string_end).
// - In Python, a docstring (a string in triple quotes that starts a statement)
//   is read like a comment. Doctests (">>>") and literal blocks (after "::")
//   in it aren't checked.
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
pub struct CodeParser {
	syntax CommentSyntax = c_syntax
}

// CommentSyntax is how a language writes comments and strings.
pub struct CommentSyntax {
	// The markers of line comments: "//", "#", "--".
	line []string
	// The start and end of block comments: ["/*", "*/"].
	blocks [][]string
	// The quotes of strings, in which comment markers aren't comments.
	quotes []rune
	// A line comment starts only at the start of a line or after a space, so
	// that "$#" and "${#x}" in shell aren't comments.
	needs_space bool
	// Two quotes in a string are a quote ('it''s'), as in SQL.
	doubled_quotes bool
	// Three quotes start a string, and one that starts a statement is a
	// docstring, as in Python.
	docstrings bool
	// The quotes, other than "`", of strings that can be on more than one line.
	multi_line_quotes []rune
	// The quotes of strings that can have "${...}", with code in it.
	dollar_quotes []rune
	// The quotes of strings that can have "\(...)", with code in it.
	paren_quotes []rune
	// An "r" before the quote (r'...') is a raw string.
	raw_strings bool
}

const c_syntax = CommentSyntax{
	line:   ['//']
	blocks: [['/*', '*/']]
	quotes: [`"`, `'`, `\``]
}

const v_syntax = CommentSyntax{
	...c_syntax
	multi_line_quotes: [`"`, `'`]
	dollar_quotes:     [`"`, `'`]
	raw_strings:       true
}

const dart_syntax = CommentSyntax{
	...c_syntax
	dollar_quotes: [`"`, `'`]
	raw_strings:   true
}

const kotlin_syntax = CommentSyntax{
	...c_syntax
	dollar_quotes: [`"`]
}

const javascript_syntax = CommentSyntax{
	...c_syntax
	dollar_quotes: [`\``]
}

const swift_syntax = CommentSyntax{
	...c_syntax
	paren_quotes: [`"`]
}

const hash_syntax = CommentSyntax{
	line:        ['#']
	quotes:      [`"`, `'`, `\``]
	needs_space: true
}

const python_syntax = CommentSyntax{
	line:       ['#']
	quotes:     [`"`, `'`]
	docstrings: true
}

const sql_syntax = CommentSyntax{
	line:           ['--']
	blocks:         [['/*', '*/']]
	quotes:         [`'`, `"`, `\``]
	doubled_quotes: true
}

const lua_syntax = CommentSyntax{
	line:   ['--']
	blocks: [['--[[', ']]']]
	quotes: [`"`, `'`]
}

// Haskell and Elm use "'" in names (x'), so it isn't a quote.
const haskell_syntax = CommentSyntax{
	line:   ['--']
	blocks: [['{-', '-}']]
	quotes: [`"`]
}

pub fn (p CodeParser) parse(src string) Document {
	return parse_text(code_text(src, p.syntax))
}

fn code_text(src string, syntax CommentSyntax) Text {
	runes := src.runes()
	input := plain_text(src)
	src_lines := src.split('\n')
	mut t := Text{}
	// The lines of the line comment so far, the line of its last line, and
	// whether it's after code.
	mut comment := []Text{}
	mut last_comment_line := -1
	mut last_was_trailing := false
	// Whether there's code on the line before i.
	mut code_on_line := false
	mut i := 0
	// A "#!" line at the start runs the file, and isn't a comment.
	if src.starts_with('#!') {
		for i < runes.len && runes[i] != `\n` {
			i++
		}
	}
	for i < runes.len {
		r := runes[i]
		line := input.lines[i]

		if r == `\n` {
			code_on_line = false
			i++
			continue
		}

		if block := block_comment_at(runes, i, syntax) {
			add_comment(mut t, comment, false, line_comment_names(src_lines, last_comment_line,
				last_was_trailing))
			comment = []Text{}
			block_is_trailing := code_on_line
			last_comment_line = -1
			mut lines := []Text{}
			mut span := Text{}
			close := block[1].runes()
			mut j := i + block[0].runes().len
			// "/**" is like the start of a line.
			mut line_start := true
			for j < runes.len && !starts_with_runes(runes, j, close) {
				c := runes[j]
				if c == `\n` {
					lines << span
					span = Text{}
					line_start = true
				} else if line_start && c in [` `, `\t`] {
					// The indentation before the "*".
				} else if line_start && c == `*` && block[0] == '/*' {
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
				mut k := j + close.len
				for k < runes.len && runes[k] != `\n` {
					k++
				}
				after := if j + close.len <= k { runes[j + close.len..k].string() } else { '' }
				declared = if after.trim_space() != '' {
					declared_names(after)
				} else {
					declaration_after(src_lines, input.lines[j])
				}
			}
			add_comment(mut t, lines, false, declared)
			i = j + close.len
			code_on_line = true
			continue
		}

		if marker := line_comment_at(runes, i, syntax) {
			trailing := code_on_line
			if trailing || last_was_trailing || line != last_comment_line + 1 {
				add_comment(mut t, comment, false, line_comment_names(src_lines, last_comment_line,
					last_was_trailing))
				comment = []Text{}
			}
			last_comment_line = line
			last_was_trailing = trailing

			// More of the marker: "///", "//!", "##", "---".
			mut j := i + marker.len
			for j < runes.len && (runes[j] == marker[marker.len - 1] || runes[j] == `!`) {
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

		if r in syntax.quotes && !is_apostrophe(runes, i) {
			if syntax.docstrings && is_triple_quote(runes, i) {
				end := triple_quote_end(runes, i)
				if !code_on_line || is_string_prefix_only(runes, i) {
					add_comment(mut t, comment, false, [])
					comment = []Text{}
					last_comment_line = -1
					add_comment(mut t, docstring_lines(input, i + 3, end - 3), true, [])
				}
				i = end
				code_on_line = true
				continue
			}
			i = string_end(runes, i, syntax)
			code_on_line = true
			continue
		}

		if r !in [` `, `\t`, `\r`] {
			code_on_line = true
		}
		i++
	}
	add_comment(mut t, comment, false, line_comment_names(src_lines, last_comment_line,
		last_was_trailing))
	return t
}

// line_comment_names is the names that the code after a line comment declares
// (see declaration_after), or none for a comment after code on its line.
fn line_comment_names(src_lines []string, last_line int, trailing bool) []string {
	if trailing || last_line < 1 {
		return []
	}
	return declaration_after(src_lines, last_line)
}

// line_comment_at is the marker of the line comment at i, if there is one.
fn line_comment_at(runes []rune, i int, syntax CommentSyntax) ?[]rune {
	for marker in syntax.line {
		m := marker.runes()
		if !starts_with_runes(runes, i, m) {
			continue
		}
		if syntax.needs_space && i > 0 && runes[i - 1] !in [` `, `\t`, `\n`, `;`] {
			continue
		}
		return m
	}
	return none
}

// block_comment_at is the start and end of the block comment at i, if there
// is one.
fn block_comment_at(runes []rune, i int, syntax CommentSyntax) ?[]string {
	for block in syntax.blocks {
		if starts_with_runes(runes, i, block[0].runes()) {
			return block
		}
	}
	return none
}

fn starts_with_runes(runes []rune, i int, s []rune) bool {
	return i + s.len <= runes.len && runes[i..i + s.len] == s
}

fn is_triple_quote(runes []rune, i int) bool {
	q := runes[i]
	return q in [`"`, `'`] && i + 2 < runes.len && runes[i + 1] == q && runes[i + 2] == q
}

// triple_quote_end is the index after the string in triple quotes at i.
fn triple_quote_end(runes []rune, i int) int {
	q := runes[i]
	mut j := i + 3
	for j + 2 < runes.len {
		if runes[j] == `\\` {
			j += 2
			continue
		}
		if runes[j] == q && runes[j + 1] == q && runes[j + 2] == q {
			return j + 3
		}
		j++
	}
	return runes.len
}

// is_apostrophe is true for a "'" after a letter or digit, which is in a word
// ("don't"), unless the letters are a string prefix (r'...', b'...').
fn is_apostrophe(runes []rune, i int) bool {
	if runes[i] != `'` || i == 0 || !is_word_char(runes[i - 1]) {
		return false
	}
	mut j := i - 1
	for j >= 0 && runes[j] in [`r`, `R`, `u`, `U`, `b`, `B`, `f`, `F`] && i - j <= 2 {
		j--
	}
	is_prefix := j < i - 1 && (j < 0 || !is_word_char(runes[j]))
	return !is_prefix
}

// is_string_prefix_only is true if the only code before the string at i on
// its line is a prefix (r, u, b or f), as in a raw docstring.
fn is_string_prefix_only(runes []rune, i int) bool {
	mut j := i - 1
	for j >= 0 && runes[j] in [`r`, `R`, `u`, `U`, `b`, `B`, `f`, `F`] {
		j--
	}
	if j == i - 1 {
		return false
	}
	for j >= 0 && runes[j] in [` `, `\t`] {
		j--
	}
	return j < 0 || runes[j] == `\n`
}

// docstring_lines is the lines of a docstring from start to end, without the
// indentation that all its lines after the first have.
fn docstring_lines(input Text, start int, end int) []Text {
	mut lines := []Text{}
	mut span := Text{}
	for k in start .. end {
		if input.runes[k] == `\n` {
			lines << span
			span = Text{}
		} else {
			span.add(input.runes[k], input.lines[k], input.cols[k])
		}
	}
	lines << span
	mut indent := -1
	for line in lines[1..] {
		n := first_non_space(line.runes, 0)
		if n < line.runes.len && (indent < 0 || n < indent) {
			indent = n
		}
	}
	mut result := []Text{}
	for k, line in lines {
		mut cut := if k == 0 { first_non_space(line.runes, 0) } else { indent }
		if cut < 0 || cut > line.runes.len {
			cut = line.runes.len
		}
		mut dedented := Text{}
		for x in cut .. line.runes.len {
			dedented.add(line.runes[x], line.lines[x], line.cols[x])
		}
		result << dedented
	}
	return result
}

// add_comment adds the lines of a comment (each without "//"), without its
// examples, grammar rules and citations, as a paragraph, or paragraphs.
//
// In a docstring, indented lines are text (as in "Args:" and its arguments).
// Its examples are doctests (">>>" to a blank line) and literal blocks (the
// indented lines after "::").
//
// declared is the names that the code after it declares: if the comment
// starts with one of them, it's quoted (see quote_declared_name).
fn add_comment(mut t Text, lines []Text, docstring bool, declared []string) {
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
	// In a docstring, the indentation of the line that ends with "::", while
	// in its literal block, or -1.
	mut literal_indent := -1
	// Only the first line of text can start with the name.
	mut first_text := true
	mut idx := 0
	for idx < lines.len {
		line := lines[idx]
		idx++
		// The space after "//".
		start := if !docstring && line.runes.len > 0 && line.runes[0] == ` ` { 1 } else { 0 }
		indent := first_non_space(line.runes, start) - start
		content := line.runes[start + indent..].string().trim_right(' \t\r')
		if literal_indent >= 0 {
			if content == '' || indent > literal_indent {
				continue
			}
			literal_indent = -1
		}
		if content == '' {
			t.end_block()
			previous_blank, previous_colon, in_example, in_item = true, false, false, false
			in_citation = false
			continue
		}
		mut from := start + indent
		// "#x = f(y)" or "//foo();", with no space after the marker, is code
		// that was commented out.
		if !docstring && start == 0 && indent == 0 && is_code_like(content) {
			t.end_block()
			previous_blank, previous_colon, in_item = false, false, false
			continue
		}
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

		if docstring {
			if content.starts_with('>>>') || in_example {
				// A doctest and its output, to the next blank line.
				t.end_block()
				in_example = true
				continue
			}
		} else if indent >= 2 && (in_example || ((previous_blank || previous_colon) && !in_item)) {
			// The text after an example is a paragraph of its own.
			t.end_block()
			in_example = true
			continue
		} else {
			in_example = false
		}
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

		// In a docstring, "name: what it is" is a field, such as an argument.
		is_field := docstring && is_field_line(content)
		is_item := indent == 0 && (list_item_marker(content.runes()) != none || is_field)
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
		if is_field && list_item_marker(content.runes()) == none {
			t.start_line()
			t.add(`-`, line.lines[from], line.cols[from])
			t.add(` `, line.lines[from], line.cols[from])
		}
		if docstring && content.ends_with('::') {
			// "Example::" is "Example:", and a literal block follows.
			literal_indent = indent
			end := line.runes.len - (line.runes.len - from - content.runes().len) - 1
			comment_inline(mut t, Text{
				runes: line.runes[..end]
				lines: line.lines[..end]
				cols:  line.cols[..end]
			}, from)
		} else {
			comment_inline(mut t, line, from)
		}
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

// is_code_like is true for code in a comment: "msg = f(x)", "foo();".
fn is_code_like(s string) bool {
	return s.contains(' = ') || s.contains('(') || s.ends_with(';') || s.ends_with('{')
		|| s.starts_with('}')
}

// is_field_line is true for "name: what it is" and "name (int): what it is",
// where the name is one to three words.
fn is_field_line(s string) bool {
	colon := s.index(': ') or { return false }
	name := s[..colon].all_before(' (')
	words := name.split(' ')
	return words.len <= 3 && words.all(it.len > 0 && it.bytes().all(it.is_letter()
		|| it.is_digit() || it in [`_`, `*`]))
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
// - "..." and '...' end at the end of the line, so that a "'" that isn't a
//   quote (such as a lifetime in Rust) doesn't hide the comments after it. In
//   some languages (see multi_line_quotes), they can be on more than one line.
// - The code in an interpolation, such as "${f('x')}", is part of the string,
//   with the strings in it (see dollar_quotes and paren_quotes).
// - A raw string (r'...', see raw_strings) has no escapes or interpolations.
// - With doubled_quotes, two quotes are a quote ('it''s').
fn string_end(runes []rune, i int, syntax CommentSyntax) int {
	quote := runes[i]
	multi_line := quote == `\`` || quote in syntax.multi_line_quotes
	raw := syntax.raw_strings && i > 0 && runes[i - 1] == `r`
		&& (i < 2 || !is_name_char(runes[i - 2]))
	escapes := !raw && !syntax.doubled_quotes

	mut j := i + 1
	for j < runes.len {
		r := runes[j]
		next := if j + 1 < runes.len { runes[j + 1] } else { rune(0) }
		if (r == `$` && next == `{` && !raw && quote in syntax.dollar_quotes)
			|| (r == `\\` && next == `(` && quote in syntax.paren_quotes) {
			j = interpolation_end(runes, j + 1, multi_line, syntax) or { return i + 1 }
			continue
		}
		if r == `\\` && escapes {
			j += 2
			continue
		}
		if r == quote {
			if syntax.doubled_quotes && next == quote {
				j += 2
				continue
			}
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
fn interpolation_end(runes []rune, i int, multi_line bool, syntax CommentSyntax) ?int {
	open := runes[i]
	close := if open == `(` { `)` } else { `}` }
	mut depth := 0
	mut j := i
	for j < runes.len {
		r := runes[j]
		if r == `\n` && !multi_line {
			return none
		}
		if r in syntax.quotes {
			end := string_end(runes, j, syntax)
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
