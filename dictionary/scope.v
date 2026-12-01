module dictionary

import os

// A Scope is the files that an entry is for, from its "files:" column. The
// patterns work like the patterns of a .gitignore file:
//
//   - "pump.v" is a file (or folder) with that name, in any folder.
//   - "/docs/pump.v" (with a "/" at the start or in the middle) is a path from
//     the base folder. The "/" at the start is only to show that.
//   - "docs/" (with a "/" at the end) is every file in a folder with that name.
//   - "*" is any characters except "/", "?" is one character, "[abc]" is one
//     of the characters (or a range, such as "[a-z]", and "[!abc]" is any
//     other character), and "**" is any number of folders.
//
// The base folder is the folder of the .vernacular.toml that has the
// dictionary, or the current folder for --dictionary.
pub struct Scope {
	base     string
	patterns []Pattern
}

struct Pattern {
	// The parts of the pattern, split at "/".
	parts []string
	// A "/" at the start or in the middle: the pattern is a path from the base
	// folder.
	anchored bool
	// A "/" at the end: the pattern is a folder.
	folder bool
}

// is_everywhere is true for an entry without a "files:" column.
fn (s Scope) is_everywhere() bool {
	return s.patterns.len == 0
}

// split_patterns splits the value of a "files:" column into its patterns,
// which are separated by spaces or commas. A "\" before a space or comma (or
// any other character) keeps it in the pattern, like a .gitignore.
fn split_patterns(value string) []string {
	mut patterns := []string{}
	mut current := []rune{}
	runes := value.runes()
	mut i := 0
	for i < runes.len {
		r := runes[i]
		if r == `\\` && i + 1 < runes.len {
			current << r
			current << runes[i + 1]
			i += 2
			continue
		}
		if r == `,` || r.str().is_blank() {
			if current.len > 0 {
				patterns << current.string()
				current = []rune{}
			}
		} else {
			current << r
		}
		i++
	}
	if current.len > 0 {
		patterns << current.string()
	}
	return patterns
}

// new_scope parses the patterns of a "files:" column.
fn new_scope(base string, patterns []string) !Scope {
	mut parsed := []Pattern{}
	for pattern in patterns {
		parsed << parse_pattern(pattern)!
	}
	return Scope{
		base:     base
		patterns: parsed
	}
}

fn parse_pattern(pattern string) !Pattern {
	if pattern.starts_with('!') {
		return error('"${pattern}": patterns that start with "!" are not supported')
	}
	folder := pattern.ends_with('/')
	mut trimmed := pattern.trim_right('/')
	anchored := trimmed.contains('/')
	trimmed = trimmed.trim_left('/')
	parts := trimmed.split('/')
	if trimmed == '' || parts.any(it == '') {
		return error('"${pattern}" is not a valid pattern')
	}
	if parts.any(it == '.' || it == '..') {
		return error('"${pattern}": a pattern can\'t have "." or ".." in it')
	}
	return Pattern{
		parts:    parts
		anchored: anchored
		folder:   folder
	}
}

// matches is true if the file at path is in the scope. A path outside of the
// base folder, or no path (stdin), is never in it.
pub fn (s Scope) matches(path string) bool {
	if s.is_everywhere() {
		return true
	}
	if path == '' {
		return false
	}
	base := os.abs_path(s.base).replace('\\', '/').trim_right('/')
	file := os.abs_path(path).replace('\\', '/')
	if !file.starts_with(base + '/') {
		return false
	}
	parts := file[base.len + 1..].split('/')
	return s.patterns.any(it.matches(parts))
}

// matches is true if the pattern matches the file (parts), or a folder that the
// file is in.
fn (p Pattern) matches(parts []string) bool {
	// The folders that the file is in, and the file itself unless the pattern
	// is a folder.
	last := if p.folder { parts.len - 1 } else { parts.len }
	for end in 1 .. last + 1 {
		if p.anchored {
			if match_parts(p.parts, parts[..end]) {
				return true
			}
		} else if match_part(p.parts[0], parts[end - 1]) {
			return true
		}
	}
	return false
}

// match_parts is true if the parts of a pattern match all of the parts of a
// path. "**" matches any number of parts.
fn match_parts(pattern []string, path []string) bool {
	if pattern.len == 0 {
		return path.len == 0
	}
	if pattern[0] == '**' {
		for skip in 0 .. path.len + 1 {
			if match_parts(pattern[1..], path[skip..]) {
				return true
			}
		}
		return false
	}
	return path.len > 0 && match_part(pattern[0], path[0]) && match_parts(pattern[1..], path[1..])
}

// match_part is true if a part of a pattern matches a file or folder name.
fn match_part(pattern string, name string) bool {
	return match_runes(pattern.runes(), name.runes())
}

fn match_runes(pattern []rune, name []rune) bool {
	if pattern.len == 0 {
		return name.len == 0
	}
	match pattern[0] {
		`*` {
			for skip in 0 .. name.len + 1 {
				if match_runes(pattern[1..], name[skip..]) {
					return true
				}
			}
			return false
		}
		`?` {
			return name.len > 0 && match_runes(pattern[1..], name[1..])
		}
		`[` {
			if end := class_end(pattern) {
				return name.len > 0 && in_class(pattern[1..end], name[0])
					&& match_runes(pattern[end + 1..], name[1..])
			}
		}
		`\\` {
			if pattern.len > 1 {
				first := name.len > 0 && name[0] == pattern[1]
				return first && match_runes(pattern[2..], name[1..])
			}
		}
		else {}
	}

	return name.len > 0 && name[0] == pattern[0] && match_runes(pattern[1..], name[1..])
}

// class_end is the position of the "]" that ends a "[...]" at the start of
// pattern. A "]" right after the "[" (or "[!") is part of the class.
fn class_end(pattern []rune) ?int {
	mut i := 1
	if i < pattern.len && (pattern[i] == `!` || pattern[i] == `^`) {
		i++
	}
	if i < pattern.len && pattern[i] == `]` {
		i++
	}
	for i < pattern.len {
		if pattern[i] == `]` {
			return i
		}
		i++
	}
	return none
}

// in_class is true if c is in a class, which is the text between "[" and "]".
fn in_class(class []rune, c rune) bool {
	negated := class.len > 0 && (class[0] == `!` || class[0] == `^`)
	chars := if negated { class[1..] } else { class }
	mut found := false
	mut i := 0
	for i < chars.len {
		if i + 2 < chars.len && chars[i + 1] == `-` {
			if c >= chars[i] && c <= chars[i + 2] {
				found = true
			}
			i += 3
		} else {
			if c == chars[i] {
				found = true
			}
			i++
		}
	}
	return found != negated
}
