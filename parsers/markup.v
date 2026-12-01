module parsers

import strconv

// Helpers for Markdown and HTML, which both have HTML tags and entities.

const entities = {
	'amp':    `&`
	'lt':     `<`
	'gt':     `>`
	'quot':   `"`
	'apos':   `'`
	'nbsp':   ` `
	'rsquo':  `’`
	'lsquo':  `‘`
	'rdquo':  `”`
	'ldquo':  `“`
	'mdash':  `—`
	'ndash':  `–`
	'hellip': `…`
	'deg':    `°`
	'times':  `×`
}

// entity is the character of the HTML entity at i ("&amp;", "&#39;") and the
// length of the entity, or 0 if there isn't one.
fn entity(runes []rune, i int) (rune, int) {
	if runes[i] != `&` {
		return 0, 0
	}
	mut j := i + 1
	for j < runes.len && j - i < 10 && runes[j] != `;` {
		j++
	}
	if j >= runes.len || runes[j] != `;` {
		return 0, 0
	}
	name := runes[i + 1..j].string()
	if name.starts_with('#x') || name.starts_with('#X') {
		code := strconv.parse_int(name[2..], 16, 32) or { return 0, 0 }
		return rune(code), j + 1 - i
	}
	if name.starts_with('#') {
		code := strconv.atoi(name[1..]) or { return 0, 0 }
		return rune(code), j + 1 - i
	}
	if r := entities[name] {
		return r, j + 1 - i
	}
	return 0, 0
}

// Tag is an HTML tag, comment or declaration.
struct Tag {
	// The name in lowercase, without "/": "p", "br". It's "" for a comment
	// or a declaration ("<!DOCTYPE html>").
	name string
	// "</p>"
	is_closing bool
	// The index after the tag.
	end int
}

// tag_at is the HTML tag at i, if there is one.
fn tag_at(runes []rune, i int) ?Tag {
	if runes[i] != `<` || i + 1 >= runes.len {
		return none
	}
	if runes[i + 1] == `!` {
		if runes.len > i + 3 && runes[i + 2] == `-` && runes[i + 3] == `-` {
			end := find_runes(runes, i + 4, '-->') or { return none }
			return Tag{
				end: end + 3
			}
		}
		end := find_runes(runes, i + 2, '>') or { return none }
		return Tag{
			end: end + 1
		}
	}
	is_closing := runes[i + 1] == `/`
	start := if is_closing { i + 2 } else { i + 1 }
	if start >= runes.len || !is_ascii_letter(runes[start]) {
		return none
	}
	mut j := start
	for j < runes.len && (is_ascii_letter(runes[j]) || is_digit(runes[j]) || runes[j] == `-`) {
		j++
	}
	name := runes[start..j].string().to_lower()
	// The end of the tag, after its attributes, which can have ">" in quotes.
	mut quote := rune(0)
	for j < runes.len {
		r := runes[j]
		if quote != 0 {
			if r == quote {
				quote = 0
			}
		} else if r == `"` || r == `'` {
			quote = r
		} else if r == `>` {
			return Tag{
				name:       name
				is_closing: is_closing
				end:        j + 1
			}
		} else if r == `<` {
			return none
		}
		j++
	}
	return none
}

// find_runes is the index of s in runes, from i.
fn find_runes(runes []rune, i int, s string) ?int {
	target := s.runes()
	for j := i; j + target.len <= runes.len; j++ {
		if runes[j..j + target.len] == target {
			return j
		}
	}
	return none
}

// word_list is the words in each line, separated by spaces.
fn word_list(lines []string) []string {
	mut words := []string{}
	for line in lines {
		words << line.split(' ')
	}
	return words
}

fn is_ascii_letter(r rune) bool {
	return (r >= `a` && r <= `z`) || (r >= `A` && r <= `Z`)
}

// list_item_marker is the index after the marker of a list item ("- ", "* ",
// "+ ", "1. ", "#. ", "a) ", "(1) "), if there is one.
fn list_item_marker(runes []rune) ?int {
	if runes.len < 2 {
		return none
	}
	mut j := 0
	if runes[0] in [`-`, `*`, `+`] {
		j = 1
	} else {
		if runes[0] == `(` {
			j = 1
		}
		start := j
		if j < runes.len && runes[j] == `#` {
			j++
		} else {
			for j < runes.len && j - start < 3 && is_digit(runes[j]) {
				j++
			}
			if j == start && j < runes.len && is_ascii_letter(runes[j]) {
				j++
			}
		}
		if j == start || j >= runes.len || runes[j] !in [`.`, `)`] {
			return none
		}
		if runes[0] == `(` && runes[j] != `)` {
			return none
		}
		j++
	}
	if j >= runes.len || runes[j] != ` ` {
		return none
	}
	return first_non_space(runes, j)
}
