module parsers

import document { Document }

// HtmlParser reads HTML. It removes the tags and reads the text between them
// as plain text, with each word at its place in the input:
//
// - Block elements (such as <p>, <h1>, <td> and <div>) are paragraphs of their
//   own. Line breaks in the HTML are spaces.
// - <li> is an item of a vertical list. A list after a paragraph that ends
//   with ":" belongs to its last sentence.
// - <head>, <script>, <style>, <pre> and comments aren't checked.
// - <code> is quoted text, like a label.
// - Entities ("&amp;") are their characters.
pub struct HtmlParser {}

pub fn (p HtmlParser) parse(src string) Document {
	return parse_text(html_text(src))
}

// Elements whose text isn't checked.
const skipped_elements = ['head', 'script', 'style', 'pre', 'svg', 'template', 'noscript', 'textarea',
	'select', 'math']

// Elements that are paragraphs of their own.
const block_elements = word_list([
	'p div h1 h2 h3 h4 h5 h6 table tr td th blockquote section article',
	'header footer nav aside main dl dt dd figure figcaption form caption',
	'hr address details summary fieldset legend body html title',
])

fn html_text(src string) Text {
	runes := src.runes()
	input := plain_text(src)
	mut t := Text{}
	mut skipping := ''
	mut i := 0
	for i < runes.len {
		r := runes[i]
		line, col := input.lines[i], input.cols[i]

		if r == `<` {
			if tag := tag_at(runes, i) {
				i = tag.end
				if skipping != '' {
					if tag.is_closing && tag.name == skipping {
						skipping = ''
					}
					continue
				}
				if tag.name in skipped_elements && !tag.is_closing {
					skipping = tag.name
				} else if tag.name in block_elements {
					t.end_block()
				} else if tag.name in ['ul', 'ol'] {
					if tag.is_closing {
						t.end_block()
					} else {
						t.join_list()
					}
				} else if tag.name == 'li' && !tag.is_closing {
					t.start_line()
					t.add(`-`, line, col)
					t.add(` `, line, col)
				} else if tag.name == 'code' {
					t.add(`"`, line, col)
				} else if tag.name == 'br' {
					t.add(` `, line, col)
				}
				continue
			}
		}
		if skipping != '' {
			i++
			continue
		}

		if r == `&` {
			c, n := entity(runes, i)
			if n > 0 {
				t.add(c, line, col)
				i += n
				continue
			}
		}

		// Line breaks in HTML are spaces, and don't start list items.
		t.add(if r in [`\n`, `\r`, `\t`] { ` ` } else { r }, line, col)
		i++
	}
	return t
}
