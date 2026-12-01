module parsers

import document { Document }

// AsciidocParser reads AsciiDoc. It removes the markup and reads the rest as
// plain text, with each word at its place in the input:
//
// - Section titles ("== Title"), block titles (".Title") and table cells
//   ("|===") are paragraphs of their own.
// - Lists ("*", "-", ".", "1.", checklists and "term:: text") are vertical
//   lists, and "+" continues an item. A list after a paragraph that ends with
//   ":" belongs to its last sentence.
// - Code isn't checked: listing, literal, passthrough and comment blocks
//   ("----", "....", "++++", "////"), blocks with a style such as "[source]",
//   literal paragraphs (indented), comments ("//"), attribute entries
//   (":name: value"), block macros ("image::", "include::") and the document
//   header.
// - Admonitions ("NOTE: ...", or "[NOTE]" and a block) start with "NOTE:",
//   "WARNING:", ..., so that the rules for notes and safety instructions check
//   them.
// - Monospace (`x`, +x+), attribute references ({name}) and keyboard, button
//   and menu macros are quoted text, like a label. Links and cross references
//   are their text. Emphasis, footnotes, anchors and escapes are removed.
pub struct AsciidocParser {}

pub fn (p AsciidocParser) parse(src string) Document {
	mut lines := []RstLine{}
	for i, line in src.split_into_lines() {
		lines << RstLine{
			number: i + 1
			col:    1
			text:   line.runes()
		}
	}
	mut t := Text{}
	mut start := 0
	// The document header: a "= Title", and the author, revision and
	// attribute lines after it, to a blank line.
	for start < lines.len && (lines[start].is_blank() || lines[start].str().starts_with('//')
		|| is_attribute_entry(lines[start].str())) {
		start++
	}
	if start < lines.len && lines[start].str().starts_with('= ') {
		t.end_block()
		asciidoc_inline(mut t, title_span(lines[start].dedent(2)))
		t.end_block()
		start++
		for start < lines.len && !lines[start].is_blank() {
			start++
		}
	}
	asciidoc_block(mut t, lines[start..])
	return parse_text(t)
}

const asciidoc_admonitions = ['NOTE', 'TIP', 'IMPORTANT', 'WARNING', 'CAUTION']

// Block styles whose content isn't checked.
const asciidoc_code_styles = ['source', 'listing', 'literal', 'stem', 'latexmath', 'asciimath',
	'plantuml', 'graphviz', 'ditaa', 'mermaid', 'svgbob', 'pass', 'comment', 'csv']

// Macros whose text isn't checked.
const asciidoc_hidden_macros = ['footnote', 'image', 'icon', 'anchor', 'indexterm', 'indexterm2',
	'video', 'audio']

// Macros whose text is quoted text.
const asciidoc_label_macros = ['kbd', 'btn', 'menu', 'pass', 'stem', 'latexmath', 'asciimath']

// asciidoc_block adds a block of lines (the document, or the content of a
// delimited block) to t.
fn asciidoc_block(mut t Text, lines []RstLine) {
	mut i := 0
	mut in_list := false
	mut previous_blank := true
	// The style of the next block, from a "[...]" line: an admonition
	// ("NOTE"), or a style whose content isn't checked ("source").
	mut admonition := ''
	mut skip_next := false
	// A "+" line attached the next block to the list item before it.
	mut continued := false
	for i < lines.len {
		line := lines[i]
		text := line.str()
		trimmed := text.trim_space()

		if line.is_blank() {
			t.end_block()
			previous_blank = true
			i++
			continue
		}

		// Comments, attribute entries, block macros and breaks.
		if (text.starts_with('//') && !text.starts_with('////'))
			|| is_attribute_entry(text) || is_block_macro(trimmed)
			|| trimmed in ["'''", '<<<', '---', '***'] {
			i++
			continue
		}

		// A block attribute line: "[source,sh]", "[NOTE]", "[[anchor]]".
		if trimmed.starts_with('[') && trimmed.ends_with(']') && !trimmed.starts_with('[[') {
			style :=
				trimmed[1..trimmed.len - 1].all_before(',').trim_left('#.%').all_before('#').all_before('.')
			if style in asciidoc_admonitions {
				admonition = style
			} else if style.to_lower() in asciidoc_code_styles || style.starts_with('source') {
				skip_next = true
			}
			i++
			continue
		}
		if trimmed.starts_with('[[') && trimmed.ends_with(']]') {
			i++
			continue
		}

		// A delimited block.
		if delimiter := block_delimiter(trimmed) {
			mut j := i + 1
			for j < lines.len && lines[j].str().trim_space() != delimiter {
				j++
			}
			content := lines[i + 1..j]
			t.end_block()
			// Listing, literal, passthrough, comment and CSV blocks are code
			// or data.
			is_code := delimiter != '--' && delimiter[0] in [`-`, `.`, `+`, `/`, `,`, `:`]
			if !skip_next && !is_code {
				if delimiter.starts_with('|') || delimiter.starts_with('!') {
					asciidoc_table(mut t, content)
				} else {
					if admonition != '' {
						add_label(mut t, admonition, line)
					}
					asciidoc_block(mut t, content)
				}
			}
			t.end_block()
			admonition, skip_next = '', false
			in_list = false
			previous_blank = true
			i = j + 1
			continue
		}

		// A section title.
		if level := section_level(trimmed) {
			t.end_block()
			asciidoc_inline(mut t, title_span(line.dedent(line.indent() + level + 1)))
			t.end_block()
			admonition, skip_next, in_list = '', false, false
			i++
			continue
		}

		// A block title: ".Title", but not ". item" or "....".
		if text.len > 1 && text[0] == `.` && text[1] != ` ` && text[1] != `.` {
			t.end_block()
			asciidoc_inline(mut t, line.dedent(1).span())
			t.end_block()
			i++
			continue
		}

		// A paragraph with a style whose content isn't checked, or a literal
		// paragraph (indented, and not part of a list item).
		if skip_next || (previous_blank && !in_list && line.indent() > 0) {
			for i < lines.len && !lines[i].is_blank() {
				i++
			}
			skip_next = false
			admonition = ''
			continue
		}

		// A list continuation: the next block belongs to the item.
		if trimmed == '+' {
			continued = in_list
			i++
			continue
		}

		if item := asciidoc_list_item(line) {
			if !in_list {
				t.join_list()
			}
			in_list = true
			t.start_line()
			t.add(`-`, line.number, line.col + line.indent())
			t.add(` `, line.number, line.col + line.indent())
			i = asciidoc_paragraph(mut t, lines, i, item, true)
			previous_blank = false
			continue
		}

		if in_list && line.indent() == 0 && previous_blank {
			in_list = false
		}
		if admonition != '' {
			add_label(mut t, admonition, line)
			admonition = ''
		}
		if continued {
			// Indented, so that it stays in the item.
			t.start_line()
			t.add(` `, line.number, line.col)
			t.add(` `, line.number, line.col)
		}
		i = asciidoc_paragraph(mut t, lines, i, line.dedent(line.indent()), continued)
		continued = false
		previous_blank = false
	}
}

// title_span is the text of a title, without the "=" (or "#") that can close
// it: "== Overview ==".
fn title_span(line RstLine) Text {
	mut span := line.span()
	mut end := span.runes.len
	for end > 0 && span.runes[end - 1] in [` `, `=`, `#`] {
		end--
	}
	return sub_span(span, 0, end)
}

// add_label adds "NOTE: " (or another admonition) at the position of line.
fn add_label(mut t Text, label string, line RstLine) {
	t.end_block()
	for r in label.runes() {
		t.add(r, line.number, line.col)
	}
	t.add(`:`, line.number, line.col)
	t.add(` `, line.number, line.col)
}

// asciidoc_paragraph adds the paragraph that starts with first (lines[i]
// without its list marker), to a blank line or a line that starts another
// block. It's the index after the paragraph. In a list item, its lines after
// the first are indented, so that they stay in the item.
fn asciidoc_paragraph(mut t Text, lines []RstLine, i int, first RstLine, in_item bool) int {
	mut span := Text{}
	mut j := i
	mut line := first
	for {
		mut text := line.text.clone()
		// A hard line break: " +" at the end.
		s := text.string()
		if s.ends_with(' +') {
			text = text[..text.len - 2].clone()
		}
		for k, r in text {
			span.add(r, line.number, line.col + k)
		}
		span.add(`\n`, line.number, line.col + line.text.len)
		j++
		if j >= lines.len || lines[j].is_blank() {
			break
		}
		next := lines[j]
		trimmed := next.str().trim_space()
		if trimmed == '+' || asciidoc_list_item(next) != none
			|| block_delimiter(trimmed) != none || section_level(trimmed) != none
			|| (trimmed.starts_with('[') && trimmed.ends_with(']')) {
			break
		}
		line = next.dedent(next.indent())
		if in_item {
			span.add(` `, line.number, line.col)
			span.add(` `, line.number, line.col)
		}
	}
	asciidoc_inline(mut t, span)
	return j
}

// asciidoc_table adds each cell of a table ("|===") as a paragraph. A cell
// starts at "|" (after its specifier, such as "2+" or "a"), and goes on to
// the next "|".
fn asciidoc_table(mut t Text, lines []RstLine) {
	mut cell := Text{}
	for line in lines {
		runes := line.text
		mut k := 0
		for k < runes.len {
			r := runes[k]
			if r == `\\` && k + 1 < runes.len && runes[k + 1] == `|` {
				cell.add(`|`, line.number, line.col + k + 1)
				k += 2
				continue
			}
			if r == `|` {
				asciidoc_inline(mut t, cell)
				t.end_block()
				cell = Text{}
				// The specifier of this cell, before the "|", isn't text.
				k++
				continue
			}
			cell.add(r, line.number, line.col + k)
			k++
		}
		cell.add(`\n`, line.number, line.col + runes.len)
	}
	asciidoc_inline(mut t, cell)
	t.end_block()
}

// asciidoc_inline adds a span (a line, or a paragraph) without its inline
// markup.
fn asciidoc_inline(mut t Text, span Text) {
	runes := span.runes
	mut i := 0
	for i < runes.len {
		r := runes[i]
		before := if i > 0 { runes[i - 1] } else { ` ` }
		next := if i + 1 < runes.len { runes[i + 1] } else { rune(0) }

		if r == `\\` && next != 0 && !is_word_char(next) {
			t.add(next, span.lines[i + 1], span.cols[i + 1])
			i += 2
			continue
		}

		// Monospace and passthrough: `x`, ``x``, +x+, ++x++, +++x+++.
		if (r == `\`` || r == `+`) && !is_word_char(before) {
			mut n := 1
			for i + n < runes.len && runes[i + n] == r {
				n++
			}
			marker := runes[i..i + n].string()
			if end := find_runes(runes, i + n, marker) {
				if end > i + n && !runes[i + n..end].contains(`\n`) {
					quoted(mut t, span, i + n, end)
					i = end + n
					continue
				}
			}
		}

		// {attribute}
		if r == `{` {
			if end := find_runes(runes, i + 1, '}') {
				inner := runes[i + 1..end]
				if inner.len > 0 && inner.all(is_word_char(it) || it in [`-`, `_`]) {
					quoted(mut t, span, i + 1, end)
					i = end + 1
					continue
				}
			}
		}

		// <<id>> and <<id,text>>
		if r == `<` && next == `<` {
			if end := find_runes(runes, i + 2, '>>') {
				inner := runes[i + 2..end].string()
				if inner.contains(',') {
					from := i + 2 + inner.all_before(',').runes().len + 1
					asciidoc_inline(mut t, sub_span(span, first_non_space(runes, from), end))
				} else {
					quoted(mut t, span, i + 2, end)
				}
				i = end + 2
				continue
			}
		}

		// [[anchor]] and [#id.role] before text
		if r == `[` && (next == `[` || next == `#` || next == `.`) {
			if end := find_runes(runes, i + 1, ']') {
				if !runes[i + 1..end].contains(` `) {
					mut after := end + 1
					if next == `[` && after < runes.len && runes[after] == `]` {
						after++
					}
					i = after
					continue
				}
			}
		}

		// Macros: name:target[text], and URLs with or without [text].
		if is_ascii_letter(r) && !is_word_char(before) {
			if m := asciidoc_macro(runes, i) {
				if m.name in asciidoc_label_macros {
					quoted(mut t, span, m.text_start, m.text_end)
				} else if m.name !in asciidoc_hidden_macros && m.text_end > m.text_start {
					asciidoc_inline(mut t, sub_span(span, m.text_start, m.text_end))
				}
				i = m.end
				continue
			}
		}

		// ((term)) is the term, and (((a, b))) isn't text.
		if r == `(` && next == `(` {
			if i + 2 < runes.len && runes[i + 2] == `(` {
				if end := find_runes(runes, i + 3, ')))') {
					i = end + 3
					continue
				}
			} else if end := find_runes(runes, i + 2, '))') {
				asciidoc_inline(mut t, sub_span(span, i + 2, end))
				i = end + 2
				continue
			}
		}

		if r == `&` {
			c, n := entity(runes, i)
			if n > 0 {
				t.add(c, span.lines[i], span.cols[i])
				i += n
				continue
			}
		}

		// Emphasis: *x*, _x_, #x#, ~x~, ^x^ and their double forms.
		if r in [`*`, `_`, `#`, `~`, `^`] && (!is_word_char(before) || !is_word_char(next)) {
			i++
			continue
		}

		t.add(r, span.lines[i], span.cols[i])
		i++
	}
}

// quoted adds span[from..to] as quoted text.
fn quoted(mut t Text, span Text, from int, to int) {
	t.add(`"`, span.lines[from], span.cols[from])
	for k in from .. to {
		t.add(span.runes[k], span.lines[k], span.cols[k])
	}
	t.add(`"`, span.lines[to - 1], span.cols[to - 1])
}

fn sub_span(span Text, from int, to int) Text {
	return Text{
		runes: span.runes[from..to]
		lines: span.lines[from..to]
		cols:  span.cols[from..to]
	}
}

struct AsciidocMacro {
	name string
	// The text in the brackets.
	text_start int
	text_end   int
	// The index after the macro.
	end int
}

// asciidoc_macro is the inline macro at i: "kbd:[Ctrl+C]", "xref:id[text]",
// "https://example.com[text]" or "https://example.com", if there is one.
fn asciidoc_macro(runes []rune, i int) ?AsciidocMacro {
	mut j := i
	for j < runes.len && (is_word_char(runes[j]) || runes[j] == `-`) {
		j++
	}
	if j >= runes.len || runes[j] != `:` {
		return none
	}
	name := runes[i..j].string()
	is_url := name in ['http', 'https', 'ftp', 'mailto', 'irc', 'file', 'link']
	if !is_url && name !in asciidoc_label_macros && name !in asciidoc_hidden_macros
		&& name !in ['xref', 'link'] {
		return none
	}
	// The target, to "[" (or a space for a URL without text).
	mut k := j + 1
	for k < runes.len && runes[k] != `[` && runes[k] !in [` `, `\t`, `\n`] {
		k++
	}
	if k < runes.len && runes[k] == `[` {
		end := find_runes(runes, k + 1, ']') or { return none }
		return AsciidocMacro{
			name:       if is_url { 'link' } else { name }
			text_start: k + 1
			text_end:   end
			end:        end + 1
		}
	}
	if !is_url || name == 'link' {
		return none
	}
	// A URL without text isn't text. Punctuation after it is the sentence's.
	for k > j && runes[k - 1] in [`.`, `,`, `;`, `:`, `)`, `!`, `?`] {
		k--
	}
	return AsciidocMacro{
		name: 'url'
		end:  k
	}
}

// is_attribute_entry is true for ":name: value", ":name!:" and ":!name:".
fn is_attribute_entry(s string) bool {
	if !s.starts_with(':') {
		return false
	}
	end := s.index_after(':', 1) or { return false }
	name := s[1..end].trim('!')
	return name.len > 0 && name.bytes().all(is_name_byte(it))
}

fn is_name_byte(b u8) bool {
	return b.is_letter() || b.is_digit() || b == `-` || b == `_`
}

// is_block_macro is true for "image::file.png[]", "include::other.adoc[]" and
// "toc::[]".
fn is_block_macro(s string) bool {
	colon := s.index('::') or { return false }
	return colon > 0 && s.ends_with(']') && s[..colon].bytes().all(it.is_letter())
		&& s[colon..].contains('[')
}

// block_delimiter is the delimiter of a delimited block: four or more of
// "-", ".", "+", "/", "=", "*" or "_", "--" (an open block), or a table
// ("|===", ",===", ":===", "!===").
fn block_delimiter(s string) ?string {
	if s == '--' {
		return s
	}
	if s.len >= 4 && s[0] in [`|`, `,`, `:`, `!`] && s[1..].trim_right('=') == '' {
		return s
	}
	if s.len >= 4 && s[0] in [`-`, `.`, `+`, `/`, `=`, `*`, `_`] && s.trim_right(s[..1]) == '' {
		return s
	}
	return none
}

// section_level is the number of "=" (or "#") of a section title ("== Title"),
// if s is one.
fn section_level(s string) ?int {
	mut n := 0
	for n < s.len && (s[n] == `=` || s[n] == `#`) {
		n++
	}
	if n == 0 || n > 6 || n >= s.len || s[n] != ` ` {
		return none
	}
	return n
}

// asciidoc_list_item is the line without its list marker ("* ", "- ", ". ",
// "1. ", "a. ", "* [x] "), if it's a list item. A description list item
// ("term:: text") is the term, ": " and the text.
fn asciidoc_list_item(line RstLine) ?RstLine {
	indent := line.indent()
	l := line.dedent(indent)
	runes := l.text
	if runes.len < 2 {
		return none
	}
	mut j := 0
	if runes[0] in [`*`, `.`] {
		for j < runes.len && runes[j] == runes[0] {
			j++
		}
	} else if runes[0] == `-` {
		j = 1
	} else {
		for j < runes.len && is_digit(runes[j]) {
			j++
		}
		if j == 0 && is_ascii_letter(runes[0]) && runes.len > 1 && runes[1] == `.` {
			j = 1
		}
		if j == 0 || j >= runes.len || runes[j] != `.` {
			return asciidoc_description_item(l)
		}
		j++
	}
	if j >= runes.len || runes[j] != ` ` {
		return asciidoc_description_item(l)
	}
	mut item := l.dedent(first_non_space(runes, j))
	// A checklist: "[ ]", "[x]", "[*]".
	s := item.str()
	if s.starts_with('[ ] ') || s.starts_with('[x] ') || s.starts_with('[*] ') {
		item = item.dedent(4)
	}
	return item
}

// asciidoc_description_item is "term:: text" (or ":::", "::::", ";;") as
// "term: text", if l is one.
fn asciidoc_description_item(l RstLine) ?RstLine {
	s := l.str()
	for marker in ['::::', ':::', '::', ';;'] {
		at := s.index(marker) or { continue }
		after := at + marker.len
		if at == 0 || (after < s.len && s[after] != ` `) || s[..at].contains('[') {
			continue
		}
		// "term::" is "term:", and the rest of the marker is spaces, so that
		// each character keeps its column.
		mut text := l.text.clone()
		start := s[..at].runes().len
		text[start] = `:`
		for k in start + 1 .. start + marker.len {
			text[k] = ` `
		}
		return RstLine{
			number: l.number
			col:    l.col
			text:   text
		}
	}
	return none
}
