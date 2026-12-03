module main

import io
import os
import parsers
import report
import rules
import strings
import tagger

const help = 'Usage: vernacular [options] [file ...]

Checks that text follows Simplified Technical English (ASD-STE100 Issue 9).
Reads stdin if no files are given, or for a file named "-".

Options:
  --mode auto|procedure|description
      The kind of text, which changes some rules. With auto (the default),
      each paragraph is a procedure if most of its sentences are
      instructions, and a description if not.
  --dictionary FILE
      Also use the words in a dictionary file. Can be given more than once.
  --root DIR
      The folder that the "files:" patterns of --dictionary are from. The
      default is the current folder.
  --strict
      Report words that are not in a dictionary (rule 1.1). Needs a dictionary
      with approved words.
  --disable RULE[,RULE...]
      Do not check these rules, such as "6.6" or "GR-6".
  --input text|markdown|html|rst|code
      The format of the input. The default is from the extension of the
      file: .md, .markdown, .mdown and .mkd are markdown, .html, .htm and
      .xhtml are html, .rst and .rest are rst, source code such as .v, .c,
      .go and .js is code (only its comments are checked), and .txt, other
      files and stdin are text. It can also be an extension, such as md or
      v, for the format of the files with that extension. Code is read in the
      language of the extension, which changes how strings are read.
  --output text|json
      The format of the report (default: text).
  --config FILE
      Use the settings in FILE, instead of the nearest .vernacular.toml.
  --no-config
      Do not use a .vernacular.toml file.
  -h, --help
      Show this help.

Some rules guess, so they report warnings, which a person must check. Exit
status is 0 if there are no problems or only warnings, 1 if there are other
problems, and 2 for errors, which are written to stderr.
'

// Options that are followed by a value, as "--mode x" or "--mode=x".
const value_options = ['--mode', '--dictionary', '--root', '--disable', '--config', '--input',
	'--output']

fn main() {
	mut out := strings.new_builder(1024)
	mut errors := strings.new_builder(256)
	code := run(os.args[1..], read_all_stdin, mut out, mut errors)
	print(out.str())
	eprint(errors.str())
	exit(code)
}

// read_all_stdin is everything on stdin. os.get_raw_stdin() stops at the end of
// the first line.
fn read_all_stdin() string {
	mut stdin := os.stdin()
	return (io.read_all(reader: stdin) or { []u8{} }).bytestr()
}

// run is the whole command line. It reads stdin only through read_stdin and
// writes only to out, so that "vernacular test" can run it the same way.
fn run(args []string, read_stdin fn () string, mut out strings.Builder, mut errors strings.Builder) int {
	if args.len > 0 && args[0] == 'test' {
		return run_tests(args[1..], mut out, mut errors)
	}

	mut cli := Settings{}
	mut config_path := ''
	mut use_config := true
	mut show_dump := false
	mut show_tags := false
	mut input := ''
	mut output := 'text'
	mut paths := []string{}
	mut root := ''
	mut i := 0
	for i < args.len {
		mut arg := args[i]
		i++

		mut value := ''
		name := arg.all_before('=')
		if name in value_options {
			if arg.contains('=') {
				value = arg.all_after('=')
			} else if i < args.len {
				value = args[i]
				i++
			} else {
				return fail(mut errors, '${arg} needs a value')
			}
			arg = name
		}

		match arg {
			'-h', '--help' {
				out.write_string(help)
				return 0
			}
			'--dump' {
				// Not in the help: it's for testing the parsers.
				show_dump = true
			}
			'--tags' {
				// Not in the help: it's for testing the tagger.
				show_tags = true
			}
			'--mode' {
				cli.mode = parse_mode(value) or { return fail(mut errors, err.msg()) }
			}
			'--dictionary' {
				cli.dictionaries << DictionaryFile{
					path: value
				}
			}
			'--root' {
				if !os.is_dir(value) {
					return fail(mut errors, '--root: no such folder: ${value}')
				}
				root = value
			}
			'--strict' {
				cli.strict = true
			}
			'--disable' {
				for id in value.split(',') {
					cli.disabled << parse_rule_id(id.trim_space()) or {
						return fail(mut errors, err.msg())
					}
				}
			}
			'--input' {
				if !parsers.is_input(value) {
					return fail(mut errors,
						'unknown input "${value}" (use ${parsers.names.join(', ')} or an extension such as v)')
				}
				input = value
			}
			'--output' {
				if value !in ['text', 'json'] {
					return fail(mut errors, 'unknown output "${value}" (use text or json)')
				}
				output = value
			}
			'--config' {
				config_path = value
			}
			'--no-config' {
				use_config = false
			}
			else {
				if arg.starts_with('-') && arg != '-' {
					return fail(mut errors, 'unknown option "${arg}"')
				}
				paths << arg
			}
		}
	}

	if paths.len == 0 {
		paths << '-'
	}

	// The patterns of the dictionaries on the command line are from --root,
	// wherever it is in the arguments.
	for mut file in cli.dictionaries {
		file.base = if root == '' { os.getwd() } else { root }
	}

	// The options for each config file, so that its dictionaries are only
	// loaded once.
	mut options := map[string]rules.Options{}
	mut files := []report.File{}
	for path in paths {
		mut config := config_path
		if config == '' && use_config {
			dir := if path == '-' { os.getwd() } else { os.dir(path) }
			config = find_config(dir) or { '' }
		}
		if config !in options {
			mut settings := Settings{}
			if config != '' {
				settings = load_config(config) or { return fail(mut errors, err.msg()) }
			}
			merged := settings.merge(cli)
			options[config] = merged.options() or { return fail(mut errors, err.msg()) }
		}

		mut name := path
		mut src := ''
		if path == '-' {
			name = '<stdin>'
			src = read_stdin()
		} else {
			src = os.read_file(path) or { return fail(mut errors, 'cannot read ${path}: ${err}') }
		}

		// The entries of the dictionaries with "files:" are only for some files.
		opts := rules.Options{
			...options[config]
			words: options[config].words.for_path(if path == '-' { '' } else { path })
		}
		parser := parsers.for_input(input, path)
		doc := parser.parse(src)
		if show_dump {
			out.write_string(doc.dump())
		} else if show_tags {
			for sentence in doc.unquoted_sentences() {
				tags := tagger.tag(sentence, opts.words)
				out.write_string(tags.map(it.str()).join(' ') + '\n')
			}
		} else {
			files << report.File{
				path:     name
				problems: rules.check(doc, opts)
			}
		}
	}

	if output == 'json' {
		out.write_string(report.json(files))
	} else {
		out.write_string(report.text(files))
	}
	return if files.any(it.problems.any(it.severity == .error)) { 1 } else { 0 }
}

// fail writes an error to stderr, for the exit status 2.
fn fail(mut errors strings.Builder, message string) int {
	errors.write_string('vernacular: ${message}\n')
	return 2
}
