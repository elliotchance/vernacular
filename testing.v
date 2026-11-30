module main

import os
import rules
import strings

// "vernacular test" runs the tests in tests/. Each test is a file with the
// input, then a "--- expected ---" line, then the exact output. Lines at the
// top starting with "# args:" are passed to vernacular as arguments. The
// input is given on stdin. A "# exit:" line at the top gives the exit status.
// Without one, the exit status must be 0 when the expected output is empty,
// and not 0 otherwise.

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

fn run_tests(args []string, mut out strings.Builder) int {
	mut update := false
	mut paths := []string{}
	for arg in args {
		if arg == '--update' {
			update = true
		} else if arg.starts_with('-') {
			return fail(mut out, 'unknown option "${arg}"')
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
			files << os.walk_ext(path, '.txt')
		} else if os.is_file(path) {
			files << path
		} else {
			return fail(mut out, 'no such test file or directory: ${path}')
		}
	}
	files.sort()

	mut passed := 0
	mut failed := 0
	for file in files {
		failure := run_test(file, update) or { err.msg() }
		if failure == '' {
			out.write_string('ok   ${file}\n')
			passed++
		} else {
			out.write_string('FAIL ${file}\n${failure}')
			failed++
		}
	}

	if check_coverage {
		dirs := os.ls(tests_dir) or { []string{} }
		for rule in rules.all() {
			prefix := 'std_${rule.id().replace('.', '_')}_'
			if !dirs.any(it.starts_with(prefix) && os.is_dir(os.join_path(tests_dir, it))) {
				out.write_string('FAIL rule ${rule.id()} has no tests in ${tests_dir}/${prefix}*/\n')
				failed++
			}
		}
	}

	out.write_string('\n${passed} passed, ${failed} failed\n')
	return if failed > 0 { 1 } else { 0 }
}

// run_test returns why the test failed, or '' if it passed. With update, it
// writes the actual output into the file instead.
fn run_test(path string, update bool) !string {
	test := parse_test(os.read_file(path)!)!

	input := test.input
	mut buf := strings.new_builder(1024)
	code := run(test.args, fn [input] () string {
		return input
	}, mut buf)
	actual := buf.str()

	if update {
		mut lines := test.header.clone()
		lines << test.input + expected_marker
		os.write_file(path, lines.join('\n') + '\n' + actual)!
		return ''
	}

	mut failure := ''
	if actual.trim_right('\n') != test.expected.trim_right('\n') {
		failure += '  expected:\n${indent(test.expected)}  actual:\n${indent(actual)}'
	}
	if want := test.exit {
		if code != want {
			failure += '  exit status is ${code}, not ${want}\n'
		}
	} else if (code == 0) != (test.expected.trim_space() == '') {
		failure += '  exit status is ${code}\n'
	}
	return failure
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
				return error('  "${line}" is not a number\n')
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
		return error('  missing a "${expected_marker}" line\n')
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

fn indent(s string) string {
	trimmed := s.trim_right('\n')
	if trimmed == '' {
		return '    (nothing)\n'
	}
	return trimmed.split('\n').map('    | ' + it + '\n').join('')
}
