module main

import os
import rules
import strings

// "vernacular test" runs the tests in tests/. Each test is a file with the
// input, then a "--- expected ---" line, then the exact output (stdout, then
// stderr). Lines at the top starting with "# args:" are passed to vernacular
// as arguments, after --no-config. The input is given on stdin. A "# exit:"
// line at the top gives the exit status. Without one, the exit status must be
// 0 when the expected output is empty or only has warnings, and not 0
// otherwise.
//
// The results are in TAP version 13 (https://testanything.org), so that other
// tools can read them. A failure has a YAML block with why it failed and, when
// the output is wrong, the expected and actual output.

const tests_dir = 'tests'
const args_prefix = '# args:'
const exit_prefix = '# exit:'
const expected_marker = '--- expected ---'

struct TestFile {
	args     []string
	exit     ?int
	header   []string
	input    string
	expected string
}

// Failure is why a test failed, or has no messages if it passed. expected and
// actual are only set when the output is wrong.
struct Failure {
	messages []string
	expected ?string
	actual   ?string
}

fn run_tests(args []string, mut out strings.Builder, mut errors strings.Builder) int {
	mut update := false
	mut paths := []string{}
	for arg in args {
		if arg == '--update' {
			update = true
		} else if arg.starts_with('-') {
			return fail(mut errors, 'unknown option "${arg}"')
		} else {
			paths << arg
		}
	}

	// Every rule must have tests, but that can only be checked when all of
	// them are run.
	check_coverage := paths.len == 0
	if paths.len == 0 {
		paths << tests_dir
	}

	mut files := []string{}
	for path in paths {
		if os.is_dir(path) {
			// Files that tests use are in "files" directories.
			files << os.walk_ext(path, '.txt').filter(!it.split(os.path_separator).contains('files'))
		} else if os.is_file(path) {
			files << path
		} else {
			return fail(mut errors, 'no such test file or directory: ${path}')
		}
	}
	files.sort()

	all_rules := if check_coverage { rules.all() } else { []rules.Rule{} }
	out.write_string('TAP version 13\n1..${files.len + all_rules.len}\n')

	mut n := 0
	mut failed := 0
	for file in files {
		n++
		failure := run_test(file, update) or {
			Failure{
				messages: [err.msg()]
			}
		}
		if failure.messages.len > 0 {
			out.write_string('not ok ${n} - ${file}\n${failure.yaml()}')
			failed++
		} else {
			out.write_string('ok ${n} - ${file}\n')
		}
	}

	dirs := os.ls(tests_dir) or { []string{} }
	for rule in all_rules {
		n++
		prefix := rules.test_prefix(rule.id())
		description := 'rule ${rule.id()} has tests in ${tests_dir}/${prefix}*/'
		if dirs.any(it.starts_with(prefix) && os.is_dir(os.join_path(tests_dir, it))) {
			out.write_string('ok ${n} - ${description}\n')
		} else {
			out.write_string('not ok ${n} - ${description}\n')
			failed++
		}
	}

	return if failed > 0 { 1 } else { 0 }
}

// run_test returns why the test failed (no messages if it passed). With update, it
// writes the actual output into the file instead.
fn run_test(path string, update bool) !Failure {
	test := parse_test(os.read_file(path)!)!

	input := test.input
	mut out := strings.new_builder(1024)
	mut errors := strings.new_builder(256)
	// A .vernacular.toml above the tests mustn't change them.
	mut args := ['--no-config']
	args << test.args
	code := run(args, fn [input] () string {
		return input
	}, mut out, mut errors)
	// stdout, then stderr.
	actual := out.str() + errors.str()

	if update {
		mut lines := test.header.clone()
		lines << test.input + expected_marker
		os.write_file(path, lines.join('\n') + '\n' + actual)!
		return Failure{}
	}

	mut messages := []string{}
	output_differs := actual.trim_right('\n') != test.expected.trim_right('\n')
	if output_differs {
		messages << 'output differs'
	}
	if want := test.exit {
		if code != want {
			messages << 'exit status is ${code}, expected ${want}'
		}
	} else if (code == 0) != expects_success(test.expected) {
		want := if code == 0 { 'non-zero' } else { '0' }
		messages << 'exit status is ${code}, expected ${want}'
	}

	if output_differs {
		return Failure{
			messages: messages
			expected: test.expected
			actual:   actual
		}
	}
	return Failure{
		messages: messages
	}
}

// expects_success is true if the output is empty, or only has warnings (and
// the summary).
fn expects_success(output string) bool {
	lines := output.split_into_lines().filter(it.trim_space() != '')
	problems := lines.filter(it.contains(': STE '))
	if lines.len == 0 {
		return true
	}
	return problems.len > 0 && problems.len == lines.len - 1
		&& problems.all(it.contains(' (warning): '))
}

// yaml is the TAP diagnostics for the failure, indented under its test point.
fn (f Failure) yaml() string {
	mut s := '  ---\n  message: ${yaml_quote(f.messages.join('; '))}\n'
	if expected := f.expected {
		s += '  expected: ${yaml_block(expected)}'
	}
	if actual := f.actual {
		s += '  actual: ${yaml_block(actual)}'
	}
	return s + '  ...\n'
}

fn yaml_quote(s string) string {
	return "'" + s.replace("'", "''") + "'"
}

// yaml_block is s as a YAML literal block, or as a quoted string when the
// first line starts with a space, which a block can't show without an
// indentation indicator (and TAP::Parser's YAML reader doesn't support one).
fn yaml_block(s string) string {
	trimmed := s.trim_right('\n')
	if trimmed == '' {
		return "''\n"
	}
	if trimmed[0] == ` ` || trimmed[0] == `\t` {
		escaped := trimmed.replace('\\', '\\\\').replace('"', '\\"').replace('\t', '\\t').replace('\n',
			'\\n')
		return '"${escaped}"\n'
	}
	return '|\n' + trimmed.split('\n').map('    ' + it + '\n').join('')
}

fn parse_test(src string) !TestFile {
	lines := src.split('\n')
	mut args := []string{}
	mut exit_status := ?int(none)
	mut start := 0
	for start < lines.len {
		line := lines[start]
		if line.starts_with(args_prefix) {
			args << line.all_after(args_prefix).fields()
		} else if line.starts_with(exit_prefix) {
			value := line.all_after(exit_prefix).trim_space()
			if !value.is_int() {
				return error('"${line}" is not a number')
			}
			exit_status = value.int()
		} else {
			break
		}
		start++
	}

	mut marker := -1
	for i in start .. lines.len {
		if lines[i] == expected_marker {
			marker = i
			break
		}
	}
	if marker < 0 {
		return error('missing a "${expected_marker}" line')
	}

	mut input := lines[start..marker].join('\n')
	if marker > start {
		input += '\n'
	}

	return TestFile{
		args:     args
		exit:     exit_status
		header:   lines[..start]
		input:    input
		expected: lines[marker + 1..].join('\n')
	}
}
