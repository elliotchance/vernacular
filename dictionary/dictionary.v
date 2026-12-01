// Package dictionary has the words that vernacular knows: its own word lists,
// which are embedded in the binary, and dictionaries that are loaded from
// files. vernacular's lists are not the dictionary of ASD-STE100, which can't
// be copied.
//
// A dictionary file has a line for each word (or phrase), with columns
// separated by "|". The first column is its forms, and the second is its part
// of speech. Each column after them has a name: "instead:" is the approved
// alternatives if it's not approved, and "files:" is the files that it's for
// (see Scope):
//
//   remove, removes, removed | v
//   utilize, utilizes, utilized | v | instead: use, uses, used
//   reamer, reamers | tn
//   eliminated | tn | files: /src/errors.v docs/errors/
//
// Blank lines and lines starting with "#" are ignored. See not_approved.txt
// for more.
module dictionary

import os

// The parts of speech. "tn" and "tv" are technical nouns and technical verbs,
// which STE permits (rules 1.5 and 1.12), so they can't have alternatives.
const parts_of_speech = ['n', 'v', 'adj', 'adv', 'prep', 'conj', 'pron', 'art', 'tn', 'tv']

// Entry is one form of a word (or phrase).
pub struct Entry {
pub:
	// The form, in lowercase, with words separated by one space.
	form string
	// The part of speech: one of parts_of_speech.
	part_of_speech string
	// The approved alternatives for this form, as choices: ["about",
	// "almost"]. It's empty if the form is approved.
	alternatives []string
}

// is_approved is true if the form can be used: it's an approved word, a
// technical noun or a technical verb.
pub fn (e Entry) is_approved() bool {
	return e.alternatives.len == 0
}

// Dictionary is the words that are known. A word added later replaces the
// same word added before, so a project's dictionary can approve a word that
// vernacular's list doesn't. An entry with a "files:" column is only used for
// the files that it's for (see for_path).
pub struct Dictionary {
mut:
	entries map[string]Entry
	// Every entry, in the order that they were added, with the files that it's
	// for.
	all []ScopedEntry
pub mut:
	// The number of words in the longest form.
	longest_phrase int = 1
	// Whether any form is approved. --strict reports every word that isn't
	// known, so it needs them.
	has_approved bool
}

struct ScopedEntry {
	entry Entry
	scope Scope
}

const builtin_src = $embed_file('not_approved.txt').to_string()
const phrasal_verbs_src = $embed_file('phrasal_verbs.txt').to_string()
const american = parse_spelling($embed_file('spelling.txt').to_string())

// builtin is vernacular's own list of words that are not approved.
pub fn builtin() Dictionary {
	mut d := Dictionary{}
	d.add(builtin_src, 'not_approved.txt', '') or { panic(err) }
	return d
}

// phrasal_verbs is vernacular's own list of phrasal verbs (rule 9.3), with
// their alternatives.
pub fn phrasal_verbs() Dictionary {
	mut d := Dictionary{}
	d.add(phrasal_verbs_src, 'phrasal_verbs.txt', '') or { panic(err) }
	return d
}

// load_file adds the words in a dictionary file. The patterns of its "files:"
// columns are paths from base (see Scope).
pub fn (mut d Dictionary) load_file(path string, base string) ! {
	src := os.read_file(path) or { return error('cannot read dictionary ${path}: ${err}') }
	d.add(src, path, base)!
}

// add adds the words in a dictionary. name is for errors, and base is the
// folder that the patterns of its "files:" columns are from.
pub fn (mut d Dictionary) add(src string, name string, base string) ! {
	for i, raw in src.split_into_lines() {
		line := raw.trim_space()
		if line == '' || line.starts_with('#') {
			continue
		}
		where := '${name}:${i + 1}'

		columns := line.split('|').map(it.trim_space())
		if columns.len < 2 {
			return error('${where}: needs the forms and the part of speech, separated by "|"')
		}
		forms := split_list(columns[0])
		if forms.len == 0 {
			return error('${where}: needs at least one form')
		}
		part_of_speech := columns[1].to_lower()
		if part_of_speech !in parts_of_speech {
			known := parts_of_speech.join(', ')
			return error('${where}: unknown part of speech "${columns[1]}" (use one of ${known})')
		}

		mut alternatives := []string{len: forms.len}
		mut approved := true
		mut scope := Scope{}
		mut named := map[string]bool{}
		for column in columns[2..] {
			key := column.all_before(':').trim_space().to_lower()
			if !column.contains(':') || key !in ['instead', 'files'] {
				return error('${where}: unknown column "${column}" (use "instead:" or "files:")')
			}
			if key in named {
				return error('${where}: "${key}:" is given more than once')
			}
			named[key] = true
			value := column.all_after(':').trim_space()
			if key == 'instead' {
				if part_of_speech in ['tn', 'tv'] {
					return error('${where}: a technical noun or verb is approved, so it has no alternatives')
				}
				alternatives = pair(forms, split_list(value)) or {
					return error('${where}: ${err}')
				}
				approved = false
			} else {
				patterns := split_patterns(value)
				if patterns.len == 0 {
					return error('${where}: "files:" needs at least one pattern')
				}
				scope = new_scope(base, patterns) or { return error('${where}: ${err}') }
			}
		}

		for j, form in forms {
			d.add_entry(Entry{
				form:           form
				part_of_speech: part_of_speech
				alternatives:   alternatives[j].split(' or ').map(it.trim_space()).filter(it != '')
			}, scope)
			if approved {
				d.has_approved = true
			}
		}
	}
}

fn (mut d Dictionary) add_entry(entry Entry, scope Scope) {
	d.all << ScopedEntry{
		entry: entry
		scope: scope
	}
	if scope.is_everywhere() {
		d.entries[entry.form] = entry
	}
	words := entry.form.split(' ').len
	if words > d.longest_phrase {
		d.longest_phrase = words
	}
}

// for_path is the dictionary for the file at path (or an empty path for
// stdin): every entry without a "files:" column, and the entries that are for
// that file.
pub fn (d Dictionary) for_path(path string) Dictionary {
	if d.all.all(it.scope.is_everywhere()) {
		return d
	}
	mut entries := map[string]Entry{}
	for scoped in d.all {
		if scoped.scope.matches(path) {
			entries[scoped.entry.form] = scoped.entry
		}
	}
	return Dictionary{
		entries:        entries
		all:            d.all
		longest_phrase: d.longest_phrase
		has_approved:   d.has_approved
	}
}

// lookup is the entry for a word or phrase (in lowercase, with words
// separated by one space).
pub fn (d Dictionary) lookup(form string) ?Entry {
	return d.entries[form] or { return none }
}

// american_spelling is the American English spelling of a word (in
// lowercase) that has British English spelling.
pub fn american_spelling(word string) ?string {
	return american[word] or { return none }
}

fn parse_spelling(src string) map[string]string {
	mut spellings := map[string]string{}
	for i, raw in src.split_into_lines() {
		line := raw.trim_space()
		if line == '' || line.starts_with('#') {
			continue
		}
		columns := line.split('|').map(it.trim_space())
		if columns.len != 2 {
			panic('spelling.txt:${i + 1}: needs 2 columns separated by "|"')
		}
		british := split_list(columns[0])
		american_forms := pair(british, split_list(columns[1])) or {
			panic('spelling.txt:${i + 1}: ${err}')
		}
		for j, word in british {
			spellings[word] = american_forms[j]
		}
	}
	return spellings
}

fn split_list(s string) []string {
	return s.split(',').map(it.trim_space().to_lower()).filter(it != '')
}

// pair gives each form its alternative. One alternative is for every form.
fn pair(forms []string, alternatives []string) ![]string {
	if alternatives.len == 1 {
		return []string{len: forms.len, init: alternatives[0]}
	}
	if alternatives.len != forms.len {
		return error('needs one alternative, or one for each form')
	}
	return alternatives
}
