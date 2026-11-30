// Package report formats problems for people (and later, for tools).
module report

import rules

// File is the problems found in one file. path is "<stdin>" for stdin.
pub struct File {
pub:
	path     string
	problems []rules.Problem
}

// text is one "path:line:col: STE rule: message" line per problem, then the
// number of problems. It's empty when there are none.
pub fn text(files []File) string {
	mut lines := []string{}
	mut total := 0
	mut with_problems := 0
	for file in files {
		for p in file.problems {
			lines << '${file.path}:${p.line}:${p.col}: STE ${p.rule}: ${p.message}'
		}
		total += file.problems.len
		if file.problems.len > 0 {
			with_problems++
		}
	}

	if total == 0 {
		return ''
	}

	mut summary := plural(total, 'problem')
	if files.len > 1 {
		summary += ' in ${plural(with_problems, 'file')}'
	}
	lines << summary
	return lines.map(it + '\n').join('')
}

fn plural(n int, word string) string {
	return if n == 1 { '1 ${word}' } else { '${n} ${word}s' }
}
