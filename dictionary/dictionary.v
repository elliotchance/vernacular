// Package dictionary has vernacular's own word lists, which are embedded in
// the binary. They're not the dictionary of ASD-STE100, which can't be copied.
module dictionary

// Entry is one form of a word (or phrase) that is not approved.
pub struct Entry {
pub:
	// The form, in lowercase, with words separated by one space.
	form string
	// The part of speech: n, v, adj, adv, prep or conj.
	part_of_speech string
	// The approved alternatives for this form, as choices: ["about",
	// "almost"].
	alternatives []string
}

const not_approved = parse_not_approved($embed_file('not_approved.txt').to_string())
const american = parse_spelling($embed_file('spelling.txt').to_string())

// longest_phrase is the number of words in the longest form that is not
// approved.
pub const longest_phrase = longest(not_approved.keys())

// not_approved_form is the entry for a word or phrase (in lowercase, with
// words separated by one space) that is not approved.
pub fn not_approved_form(form string) ?Entry {
	return not_approved[form] or { return none }
}

// american_spelling is the American English spelling of a word (in
// lowercase) that has British English spelling.
pub fn american_spelling(word string) ?string {
	return american[word] or { return none }
}

// parse_not_approved reads not_approved.txt. Any mistake in it panics, so
// that it's found by the tests.
fn parse_not_approved(src string) map[string]Entry {
	mut entries := map[string]Entry{}
	for n, line in data_lines(src) {
		columns := line.split('|').map(it.trim_space())
		if columns.len != 3 {
			panic('not_approved.txt:${n}: needs 3 columns separated by "|"')
		}
		forms := split_list(columns[0])
		alternatives := pair(forms, split_list(columns[2]), 'not_approved.txt', n)
		for i, form in forms {
			entries[form] = Entry{
				form:           form
				part_of_speech: columns[1]
				alternatives:   alternatives[i].split(' or ').map(it.trim_space())
			}
		}
	}
	return entries
}

fn parse_spelling(src string) map[string]string {
	mut spellings := map[string]string{}
	for n, line in data_lines(src) {
		columns := line.split('|').map(it.trim_space())
		if columns.len != 2 {
			panic('spelling.txt:${n}: needs 2 columns separated by "|"')
		}
		british := split_list(columns[0])
		american_forms := pair(british, split_list(columns[1]), 'spelling.txt', n)
		for i, word in british {
			spellings[word] = american_forms[i]
		}
	}
	return spellings
}

// data_lines is the lines of a data file that aren't blank or comments, by
// their line number.
fn data_lines(src string) map[int]string {
	mut lines := map[int]string{}
	for i, line in src.split_into_lines() {
		trimmed := line.trim_space()
		if trimmed != '' && !trimmed.starts_with('#') {
			lines[i + 1] = trimmed
		}
	}
	return lines
}

fn split_list(s string) []string {
	return s.split(',').map(it.trim_space().to_lower()).filter(it != '')
}

// pair gives each form its alternative. One alternative is for every form.
fn pair(forms []string, alternatives []string, file string, line int) []string {
	if alternatives.len == 1 {
		return []string{len: forms.len, init: alternatives[0]}
	}
	if forms.len == 0 || alternatives.len != forms.len {
		panic('${file}:${line}: needs one alternative, or one for each form')
	}
	return alternatives
}

fn longest(forms []string) int {
	mut max := 1
	for form in forms {
		words := form.split(' ').len
		if words > max {
			max = words
		}
	}
	return max
}
