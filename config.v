module main

import dictionary
import os
import rules
import toml

// A project can have a .vernacular.toml file with settings for the documents
// in its folder and the folders inside it:
//
//   mode = "description"
//   strict = true
//   disable = ["6.6", "GR-6"]
//   dictionaries = ["glossary.txt"]
//
// For each file that's checked, vernacular uses the .vernacular.toml file in
// its folder, or the nearest folder above it (for stdin, from the current
// folder). Paths in it are relative to its folder. The command line's options
// are used together with it: --mode replaces "mode", and the others add to it.

const config_name = '.vernacular.toml'

// Settings are what can be set in .vernacular.toml or on the command line.
struct Settings {
mut:
	mode         ?rules.Mode
	strict       bool
	disabled     []string
	dictionaries []DictionaryFile
}

// DictionaryFile is a dictionary to load. The patterns of its "files:" columns
// are paths from base: the folder of the .vernacular.toml that has it, or
// --root (the current folder by default) for --dictionary.
struct DictionaryFile {
	path string
mut:
	base string
}

// merge is s with other's settings added, or replacing its mode.
fn (s Settings) merge(other Settings) Settings {
	mut merged := s
	if mode := other.mode {
		merged.mode = mode
	}
	merged.strict = s.strict || other.strict
	merged.disabled << other.disabled
	merged.dictionaries << other.dictionaries
	return merged
}

// options are the settings for the rules. The dictionaries are loaded now.
fn (s Settings) options() !rules.Options {
	mut words := dictionary.builtin()
	for file in s.dictionaries {
		words.load_file(file.path, file.base)!
	}
	if s.strict && !words.has_approved {
		return error('strict needs a dictionary with approved words (use --dictionary)')
	}
	return rules.Options{
		mode:     s.mode or { rules.Mode.auto }
		words:    words
		strict:   s.strict
		disabled: s.disabled
	}
}

fn load_config(path string) !Settings {
	doc := toml.parse_file(path) or { return error('${path}: ${err}') }
	mut s := Settings{}
	for key, value in doc.to_any().as_map() {
		match key {
			'mode' {
				if value !is string {
					return error('${path}: "mode" must be a string')
				}
				s.mode = parse_mode(value.string()) or { return error('${path}: ${err}') }
			}
			'strict' {
				if value !is bool {
					return error('${path}: "strict" must be true or false')
				}
				s.strict = value.bool()
			}
			'disable' {
				for id in config_strings(path, key, value)! {
					s.disabled << parse_rule_id(id) or { return error('${path}: ${err}') }
				}
			}
			'dictionaries' {
				for file in config_strings(path, key, value)! {
					s.dictionaries << DictionaryFile{
						path: if os.is_abs_path(file) {
							file
						} else {
							os.join_path(os.dir(path), file)
						}
						base: os.dir(path)
					}
				}
			}
			else {
				return error('${path}: unknown setting "${key}"')
			}
		}
	}
	return s
}

fn config_strings(path string, key string, value toml.Any) ![]string {
	if value !is []toml.Any {
		return error('${path}: "${key}" must be a list of strings')
	}
	mut strings := []string{}
	for item in value.array() {
		if item !is string {
			return error('${path}: "${key}" must be a list of strings')
		}
		strings << item.string()
	}
	return strings
}

// find_config is the nearest .vernacular.toml for files in dir.
fn find_config(dir string) ?string {
	mut current := os.real_path(dir)
	for {
		path := os.join_path(current, config_name)
		if os.is_file(path) {
			return path
		}
		parent := os.dir(current)
		if parent == current {
			return none
		}
		current = parent
	}
	return none
}

fn parse_mode(value string) !rules.Mode {
	return match value {
		'auto' { rules.Mode.auto }
		'procedure' { rules.Mode.procedure }
		'description' { rules.Mode.description }
		else { error('unknown mode "${value}"') }
	}
}

// parse_rule_id is the id of a rule, as the rule has it: "gr-6" is "GR-6".
fn parse_rule_id(id string) !string {
	rule := rules.find(id) or { return error('unknown rule "${id}"') }
	return rule.id()
}
