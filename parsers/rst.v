module parsers

import document { Document }

// RstParser reads reStructuredText (and Sphinx's directives and roles). It
// removes the markup and reads the rest as plain text, with each word at its
// place in the input:
//
// - Section titles, and the cells of tables (grid, simple and "list-table"),
//   are paragraphs of their own.
// - Bullet and enumerated lists are vertical lists. A list after a paragraph
//   that ends with ":" belongs to its last sentence.
// - Code isn't checked: literal blocks (after "::"), and directives such as
//   "code-block", "literalinclude", "math", "toctree" and "contents". Nor are
//   comments, targets and substitution definitions.
// - The admonitions "note", "warning", "caution" and "danger" start with
//   "NOTE:", "WARNING:", ..., so that the rules for notes and safety
//   instructions check them.
// - Other directives (such as Sphinx's "function", or vsql's "vfunc") have a
//   signature, which isn't checked, and a description, which is.
// - Inline literals (``x``) and roles for code (:func:`x`) are quoted text,
//   like a label. :ref:`Title <label>` and `text <url>`_ are their text.
//   Emphasis, footnote references and escapes are removed.
pub struct RstParser {}

pub fn (p RstParser) parse(src string) Document {
	mut t := Text{}
	lines := src.split_into_lines().map(RstLine{
		text: it.runes()
	})
	mut numbered := []RstLine{}
	for i, line in lines {
		numbered << RstLine{
			number: i + 1
			col:    1
			text:   line.text
		}
	}
	rst_block(mut t, numbered)
	return parse_text(t)
}

// RstLine is a line of the input, maybe without its indentation. col is the
// column of text[0] in the input.
struct RstLine {
	number int
	col    int
	text   []rune
}

fn (l RstLine) is_blank() bool {
	return l.text.all(it in [` `, `\t`])
}

fn (l RstLine) indent() int {
	return first_non_space(l.text, 0)
}

// dedent is the line without its first n characters.
fn (l RstLine) dedent(n int) RstLine {
	k := if n > l.text.len { l.text.len } else { n }
	return RstLine{
		number: l.number
		col:    l.col + k
		text:   l.text[k..]
	}
}

// span is the line, with the position of each character.
fn (l RstLine) span() Text {
	mut span := Text{}
	for k, r in l.text {
		span.add(r, l.number, l.col + k)
	}
	return span
}

fn (l RstLine) str() string {
	return l.text.string()
}

// Directives whose content isn't checked, since it's code, a list of links,
// or an image.
const rst_skipped_directives = word_list([
	'code-block code sourcecode literalinclude highlight math raw image',
	'figure include toctree contents csv-table table graphviz autosummary',
	'productionlist parsed-literal',
])

// Admonitions, and the label that starts them.
const rst_admonitions = {
	'note':      'NOTE'
	'warning':   'WARNING'
	'caution':   'CAUTION'
	'danger':    'DANGER'
	'attention': 'ATTENTION'
	'important': 'IMPORTANT'
	'tip':       'TIP'
	'hint':      'HINT'
	'error':     'ERROR'
	'seealso':   'SEE ALSO'
}

// Roles whose text is code or a name, which is quoted text.
const rst_code_roles = word_list([
	'code literal samp kbd file command envvar option func meth class attr',
	'data const var obj mod exc macro type member struct enum memory',
])

// rst_block adds a block of lines (the document, or the content of a
// directive) to t.
fn rst_block(mut t Text, lines []RstLine) {
	mut i := 0
	mut in_list := false
	for i < lines.len {
		line := lines[i]
		next := if i + 1 < lines.len { lines[i + 1] } else { RstLine{} }

		if line.is_blank() {
			t.end_block()
			i++
			continue
		}

		indent := line.indent()
		content := line.dedent(indent)
		text := content.str()

		// An adornment: a transition, or the overline or underline of a title.
		if is_adornment(text) {
			t.end_block()
			i++
			continue
		}
		// A section title, with an underline (and maybe an overline).
		if is_adornment(next.str().trim_space())
			&& next.str().trim_space().len >= text.trim_space().len {
			t.end_block()
			rst_inline(mut t, content.span())
			t.end_block()
			in_list = false
			i += 2
			continue
		}

		if text.starts_with('.. ') || text == '..' {
			i = rst_explicit(mut t, lines, i, indent)
			in_list = false
			continue
		}

		if is_simple_table_border(text) {
			i = rst_simple_table(mut t, lines, i)
			continue
		}
		if text.starts_with('+-') || text.starts_with('+=') {
			i = rst_grid_table(mut t, lines, i)
			continue
		}

		if marker := list_item_marker(content.text) {
			if !in_list {
				t.join_list()
			}
			in_list = true
			t.start_line()
			// The text parser has no "+" or "#." markers.
			mut k := 0
			for k < marker && content.text[k] != ` ` {
				r := if content.text[k] in [`+`, `#`] { `-` } else { content.text[k] }
				if !(content.text[k] == `.` && content.text[0] == `#`) {
					t.add(r, content.number, content.col + k)
				}
				k++
			}
			t.add(` `, content.number, content.col + k)
			i = rst_paragraph(mut t, lines, i, content.dedent(marker), indent)
			continue
		}

		if in_list && indent == 0 {
			in_list = false
		}
		for k in 0 .. indent {
			t.add(` `, line.number, line.col + k)
		}
		i = rst_paragraph(mut t, lines, i, content, indent)
	}
}

// rst_paragraph adds the paragraph that starts with first (lines[i] without
// its indentation and list marker), to the next blank line. Inline markup can
// go across lines (``DROP SCHEMA ...\n CASCADE``), so the paragraph is read as
// a whole. It's the index after the paragraph, and after the literal block
// that follows it if it ends with "::".
fn rst_paragraph(mut t Text, lines []RstLine, i int, first RstLine, indent int) int {
	mut span := Text{}
	mut j := i
	mut line := first
	mut literal := false
	for {
		mut text := line.text.clone()
		mut last := j + 1 >= lines.len || lines[j + 1].is_blank()
		if !last {
			next_indent := lines[j + 1].indent()
			next := lines[j + 1].dedent(next_indent)
			last = list_item_marker(next.text) != none || next.str().starts_with('.. ')
		}
		trimmed := text.string().trim_right(' \t')
		if last && trimmed.ends_with('::') {
			literal = true
			text = trimmed.runes()
			// "Text::" is "Text:", and " ::" or "::" is nothing.
			end := text.len - 2
			keep := if end > 0 && text[end - 1] !in [` `, `\t`] { end + 1 } else { end }
			text = text[..keep].clone()
		}
		for k, r in text {
			span.add(r, line.number, line.col + k)
		}
		span.add(`\n`, line.number, line.col + line.text.len)
		j++
		if last {
			break
		}
		next_indent := lines[j].indent()
		for k in 0 .. next_indent {
			span.add(` `, lines[j].number, lines[j].col + k)
		}
		line = lines[j].dedent(next_indent)
	}
	rst_inline(mut t, span)
	if literal {
		t.end_block()
		j = skip_indented(lines, j, indent)
	}
	return j
}

// rst_explicit adds an explicit markup block (".. ") at lines[i]: a directive,
// a footnote, or a comment or target, which aren't checked. It's the index
// after the block.
fn rst_explicit(mut t Text, lines []RstLine, i int, indent int) int {
	line := lines[i].dedent(indent + 3)
	text := line.str()
	end := skip_indented(lines, i + 1, indent)
	content := lines[i + 1..end].map(it.dedent(content_indent(lines[i + 1..end])))
	t.end_block()

	// A footnote or a citation: ".. [1] Text".
	if text.starts_with('[') && text.contains('] ') {
		k := text.index('] ') or { 0 } + 2
		first := line.dedent(text[..k].runes().len)
		mut block := [first]
		block << content
		rst_paragraph_lines(mut t, block)
		t.end_block()
		return end
	}

	if !text.contains('::') || text.starts_with('_') || text.starts_with('|') {
		// A comment, a target or a substitution definition.
		return end
	}
	name := text.all_before('::').trim_space().to_lower()
	args := line.dedent(text.all_before('::').runes().len + 2)
	directive := name.all_after_last(':')
	if directive in rst_skipped_directives {
		return end
	}
	if directive == 'list-table' {
		rst_list_table(mut t, without_options(content))
		return end
	}
	if label := rst_admonitions[directive] {
		for k, r in label.runes() {
			t.add(r, lines[i].number, lines[i].col + indent + 3 + k)
		}
		t.add(`:`, lines[i].number, lines[i].col + indent + 3 + label.len)
		t.add(` `, lines[i].number, lines[i].col + indent + 3 + label.len)
		mut block := []RstLine{}
		if !args.is_blank() {
			block << args.dedent(args.indent())
		}
		block << without_options(content)
		rst_block(mut t, block)
		t.end_block()
		return end
	}
	// Other directives have a signature (the arguments), which is code, and a
	// description.
	rst_block(mut t, without_options(content))
	t.end_block()
	return end
}

// rst_paragraph_lines adds lines as one paragraph.
fn rst_paragraph_lines(mut t Text, lines []RstLine) {
	mut span := Text{}
	for line in lines {
		if line.is_blank() {
			continue
		}
		l := line.dedent(line.indent())
		for k, r in l.text {
			span.add(r, l.number, l.col + k)
		}
		span.add(`\n`, l.number, l.col + l.text.len)
	}
	rst_inline(mut t, span)
}

// rst_list_table adds each cell of a "list-table" as a paragraph:
//
//   * - Cell
//     - Cell
fn rst_list_table(mut t Text, lines []RstLine) {
	for line in lines {
		if line.is_blank() {
			continue
		}
		mut l := line.dedent(line.indent())
		mut starts_cell := false
		for l.text.len >= 2 && l.text[0] in [`*`, `-`] && l.text[1] == ` ` {
			l = l.dedent(2)
			l = l.dedent(l.indent())
			starts_cell = true
		}
		if starts_cell {
			t.end_block()
		}
		rst_inline(mut t, l.span())
		t.add(`\n`, l.number, l.col + l.text.len)
	}
	t.end_block()
}

// rst_simple_table adds each cell of a simple table as a paragraph (see
// simple_table_cells), and is the index after the table.
fn rst_simple_table(mut t Text, lines []RstLine, i int) int {
	cells, j := simple_table_cells(lines, i)
	for cell in cells {
		t.end_block()
		rst_inline(mut t, cell)
	}
	t.end_block()
	return j
}

// rst_grid_table adds each cell of a grid table as a paragraph (see
// grid_table_cells), and is the index after the table.
fn rst_grid_table(mut t Text, lines []RstLine, i int) int {
	cells, j := grid_table_cells(lines, i)
	for cell in cells {
		t.end_block()
		rst_inline(mut t, cell)
	}
	t.end_block()
	return j
}

// simple_table_cells is the text of each cell of the simple table that starts
// at lines[i] (row by row), and the index after the table. The table ends at a
// border with a blank line after it, or at its third border (after the
// header). A line whose first column is blank continues the cells of the row
// before it:
//
//   =====  ===============
//   A      B
//   =====  ===============
//   TRUE   FALSE, and more
//          on another line.
//   =====  ===============
fn simple_table_cells(lines []RstLine, i int) ([]Text, int) {
	border := lines[i].dedent(lines[i].indent())
	mut columns := [][]int{}
	mut k := 0
	for k < border.text.len {
		if border.text[k] == `=` {
			start := k
			for k < border.text.len && border.text[k] == `=` {
				k++
			}
			columns << [start, k]
		} else {
			k++
		}
	}
	offset := lines[i].indent()
	mut rows := [][]Text{}
	mut j := i + 1
	mut borders := 1
	for j < lines.len {
		line := lines[j]
		if is_simple_table_border(line.str()) {
			j++
			borders++
			if j >= lines.len || lines[j].is_blank() || borders == 3 {
				break
			}
			continue
		}
		if line.is_blank() {
			j++
			continue
		}
		first_column_blank := line.text.len <= offset + columns[0][1]
			|| line.text[offset..offset + columns[0][1]].all(it == ` `)
		if !first_column_blank || rows.len == 0 {
			rows << []Text{len: columns.len}
		}
		mut row := rows.last().clone()
		for c, column in columns {
			start := offset + column[0]
			// The last column goes to the end of the line.
			mut end := if c == columns.len - 1 { line.text.len } else { offset + column[1] }
			if end > line.text.len {
				end = line.text.len
			}
			if start >= end {
				continue
			}
			for x in start .. end {
				row[c].add(line.text[x], line.number, line.col + x)
			}
			row[c].add(`\n`, line.number, line.col + end)
		}
		rows[rows.len - 1] = row
		j++
	}
	mut cells := []Text{}
	for row in rows {
		cells << row
	}
	return cells, j
}

// grid_table_cells is the text of each cell of the grid table that starts at
// lines[i] (row by row), and the index after the table. The "+" of the border
// above a row separate its cells, and a cell can be on more than one line:
//
//   +------+-----------------+
//   | Pump | It moves the    |
//   |      | fuel.           |
//   +------+-----------------+
fn grid_table_cells(lines []RstLine, i int) ([]Text, int) {
	mut cells := []Text{}
	mut row := []Text{}
	// The place of each "+" in the last border.
	mut columns := []int{}
	mut j := i
	for j < lines.len {
		line := lines[j].dedent(lines[j].indent())
		if line.text.len == 0 || line.text[0] !in [`+`, `|`] {
			break
		}
		if line.text[0] == `+` {
			cells << row
			row = []Text{}
			columns = []int{}
			for k, r in line.text {
				if r == `+` {
					columns << k
				}
			}
		} else {
			if row.len == 0 {
				row = []Text{len: columns.len - 1}
			}
			for c in 0 .. row.len {
				start := columns[c] + 1
				end := if columns[c + 1] < line.text.len { columns[c + 1] } else { line.text.len }
				if start >= end {
					continue
				}
				for x in start .. end {
					row[c].add(line.text[x], line.number, line.col + x)
				}
				row[c].add(`\n`, line.number, line.col + end)
			}
		}
		j++
	}
	cells << row
	return cells, j
}

// rst_inline adds span (a line, or a paragraph) without inline markup.
fn rst_inline(mut t Text, span Text) {
	runes := span.runes
	mut i := 0
	for i < runes.len {
		r := runes[i]
		before := if i > 0 { runes[i - 1] } else { ` ` }
		next := if i + 1 < runes.len { runes[i + 1] } else { rune(0) }

		if r == `\\` {
			if next != 0 {
				t.add(next, span.lines[i + 1], span.cols[i + 1])
			}
			i += 2
			continue
		}

		// ``literal``
		if r == `\`` && next == `\`` {
			if end := find_runes(runes, i + 2, '``') {
				t.add(`"`, span.lines[i], span.cols[i])
				for k in i + 2 .. end {
					t.add(runes[k], span.lines[k], span.cols[k])
				}
				t.add(`"`, span.lines[end], span.cols[end])
				i = end + 2
				continue
			}
		}

		// :role:`text`
		if r == `:` && !is_word_char(before) {
			if role := rst_role(runes, i) {
				rst_interpreted(mut t, span, role.text_start, role.text_end, role.is_code)
				i = role.end
				continue
			}
		}

		// `text <url>`_, `text`_ and `text`
		if r == `\`` {
			if end := find_runes(runes, i + 1, '`') {
				mut after := end + 1
				is_link := after < runes.len && runes[after] == `_`
				for after < runes.len && runes[after] == `_` {
					after++
				}
				rst_interpreted(mut t, span, i + 1, end, !is_link)
				i = after
				continue
			}
		}

		// Footnote references: [1]_, [#]_, [name]_.
		if r == `[` {
			if end := find_runes(runes, i + 1, ']_') {
				if !runes[i + 1..end].contains(` `) {
					i = end + 2
					continue
				}
			}
		}

		// The "_" of a link reference: "vsql_".
		if r == `_` && is_word_char(before) && !is_word_char(next) {
			i++
			continue
		}

		// Emphasis: *text* and **text**.
		if r == `*` && (!is_word_char(before) || !is_word_char(next)) {
			i++
			continue
		}

		if is_url_start(runes, i, runes.len) && !is_word_char(before) {
			mut end := i
			for end < runes.len && runes[end] !in [` `, `\t`, `\n`, `>`] {
				end++
			}
			for end > i && runes[end - 1] in [`.`, `,`, `;`, `:`, `)`, `!`, `?`] {
				end--
			}
			i = end
			continue
		}

		t.add(r, span.lines[i], span.cols[i])
		i++
	}
}

struct RstRole {
	// The text between the backquotes.
	text_start int
	text_end   int
	// The index after the role.
	end     int
	is_code bool
}

// rst_role is the role at i (":func:`x`", ":c:macro:`x`"), if there is one.
fn rst_role(runes []rune, i int) ?RstRole {
	mut j := i + 1
	for j < runes.len && (is_word_char(runes[j]) || runes[j] in [`:`, `-`, `.`]) {
		j++
	}
	if j < 2 || j >= runes.len || runes[j] != `\`` || runes[j - 1] != `:` {
		return none
	}
	name := runes[i + 1..j - 1].string()
	end := find_runes(runes, j + 1, '`') or { return none }
	short := name.all_after_last(':')
	return RstRole{
		text_start: j + 1
		text_end:   end
		end:        end + 1
		is_code:    short in rst_code_roles || short.starts_with('v')
	}
}

// rst_interpreted adds the text of a role or a link at span[from..to]. "Title
// <target>" is its title. Without a title, a reference ("cli:app") or code is
// quoted text.
fn rst_interpreted(mut t Text, span Text, from int, to int, is_code bool) {
	runes := span.runes
	inner := runes[from..to].string()
	if !is_code && inner.contains(' <') && inner.ends_with('>') {
		title_end := from + inner.all_before_last(' <').runes().len
		for k in from .. title_end {
			t.add(runes[k], span.lines[k], span.cols[k])
		}
		return
	}
	t.add(`"`, span.lines[from - 1], span.cols[from - 1])
	for k in from .. to {
		t.add(runes[k], span.lines[k], span.cols[k])
	}
	t.add(`"`, span.lines[to], span.cols[to])
}

// is_adornment is true for a line of one punctuation character, such as
// "=====" or "-----", which is under (or over) a title, or a transition.
fn is_adornment(s string) bool {
	if s.len < 3 {
		return false
	}
	c := s[0]
	return !c.is_letter() && !c.is_digit() && c != ` ` && s.bytes().all(it == c)
}

// is_simple_table_border is true for "===== =====", with two or more columns.
fn is_simple_table_border(s string) bool {
	trimmed := s.trim_space()
	return trimmed.starts_with('=') && trimmed.contains(' ') && trimmed.trim('= ') == ''
}

// skip_indented is the index of the first line from i that isn't blank and is
// indented by indent or less.
fn skip_indented(lines []RstLine, i int, indent int) int {
	mut j := i
	for j < lines.len && (lines[j].is_blank() || lines[j].indent() > indent) {
		j++
	}
	// Blank lines at the end belong to what follows.
	for j > i && lines[j - 1].is_blank() {
		j--
	}
	return j
}

// content_indent is the smallest indentation of the lines that aren't blank.
fn content_indent(lines []RstLine) int {
	mut indent := -1
	for line in lines {
		if !line.is_blank() && (indent < 0 || line.indent() < indent) {
			indent = line.indent()
		}
	}
	return if indent < 0 { 0 } else { indent }
}

// without_options is the content of a directive without its options
// (":header-rows: 1") and the blank lines at the start.
fn without_options(lines []RstLine) []RstLine {
	mut i := 0
	for i < lines.len && (lines[i].is_blank() || is_option(lines[i].str())) {
		i++
	}
	return lines[i..]
}

// is_option is true for ":header-rows: 1" and ":local:", but not for a role
// (":vfunc:`x`").
fn is_option(s string) bool {
	if !s.starts_with(':') {
		return false
	}
	end := s.index_after(':', 1) or { return false }
	return end > 1 && (end + 1 == s.len || s[end + 1] == ` `)
}
