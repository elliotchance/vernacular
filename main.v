module main

import os
import parser
import report
import rules
import strings

const help = 'Usage: vernacular [options] [file ...]

Checks that text follows Simplified Technical English (ASD-STE100). Reads
stdin if no files are given, or for a file named "-".

Options:
  --mode procedure|description
      The kind of text, which changes some limits (default: procedure).
  -h, --help
      Show this help.

Exit status is 0 if there are no problems, 1 if there are, and 2 for errors.
'

fn main() {
	mut out := strings.new_builder(1024)
	code := run(os.args[1..], fn () string {
		return os.get_raw_stdin().bytestr()
	}, mut out)
	print(out.str())
	exit(code)
}

// run is the whole command line. It reads stdin only through read_stdin and
// writes only to out, so that "vernacular test" can run it the same way.
fn run(args []string, read_stdin fn () string, mut out strings.Builder) int {
	if args.len > 0 && args[0] == 'test' {
		return run_tests(args[1..], mut out)
	}

	mut opts := rules.Options{}
	mut show_dump := false
	mut paths := []string{}
	mut i := 0
	for i < args.len {
		arg := args[i]
		i++
		if arg == '-h' || arg == '--help' {
			out.write_string(help)
			return 0
		} else if arg == '--dump' {
			// Not in the help: it's for testing the parsers.
			show_dump = true
		} else if arg == '--mode' || arg.starts_with('--mode=') {
			mut value := arg.all_after('--mode=')
			if arg == '--mode' {
				if i >= args.len {
					return fail(mut out, '--mode needs a value')
				}
				value = args[i]
				i++
			}
			opts = rules.Options{
				mode: match value {
					'procedure' { rules.Mode.procedure }
					'description' { rules.Mode.description }
					else { return fail(mut out, 'unknown mode "${value}"') }
				}
			}
		} else if arg.starts_with('-') && arg != '-' {
			return fail(mut out, 'unknown option "${arg}"')
		} else {
			paths << arg
		}
	}

	if paths.len == 0 {
		paths << '-'
	}

	mut files := []report.File{}
	for path in paths {
		mut name := path
		mut src := ''
		if path == '-' {
			name = '<stdin>'
			src = read_stdin()
		} else {
			src = os.read_file(path) or { return fail(mut out, 'cannot read ${path}: ${err}') }
		}

		doc := parser.for_path(path).parse(src)
		if show_dump {
			out.write_string(doc.dump())
		} else {
			files << report.File{
				path:     name
				problems: rules.check(doc, opts)
			}
		}
	}

	out.write_string(report.text(files))
	return if files.any(it.problems.len > 0) { 1 } else { 0 }
}

fn fail(mut out strings.Builder, message string) int {
	out.write_string('vernacular: ${message}\n')
	return 2
}
