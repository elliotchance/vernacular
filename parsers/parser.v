// Package parsers turns input into a Document. There's one parser for each
// input format.
module parsers

import document

pub interface Parser {
	parse(src string) document.Document
}

// globs are the names for --input, and the files that are read as each one,
// matched to the name of the file (ignoring case). "*" is any characters. A
// file that no glob matches, and stdin, is text. Each programming language is
// read by the code parser, with its comment syntax (see syntax_for), and one
// name can be the input of several kinds of file: C is read as C++.
const globs = {
	'cmake':      ['*.cmake']
	'cpp':        ['*.c', '*.cc', '*.cpp', '*.cxx', '*.h', '*.hpp']
	'crystal':    ['*.cr']
	'csharp':     ['*.cs']
	'dart':       ['*.dart']
	'dockerfile': ['Containerfile', 'Dockerfile', 'Dockerfile.*']
	'elixir':     ['*.ex', '*.exs']
	'elm':        ['*.elm']
	'go':         ['*.go']
	'haskell':    ['*.hs']
	'html':       ['*.htm', '*.html', '*.xhtml']
	'java':       ['*.java']
	'javascript': ['*.js', '*.jsx', '*.mjs']
	'julia':      ['*.jl']
	'kotlin':     ['*.kt', '*.kts']
	'lua':        ['*.lua']
	'makefile':   ['GNUmakefile', 'Makefile', '*.mk']
	'markdown':   ['*.markdown', '*.md', '*.mdown', '*.mkd']
	'nim':        ['*.nim']
	'perl':       ['*.pl', '*.pm']
	'python':     ['*.py', '*.pyi', '*.pyw']
	'r':          ['*.r']
	'rst':        ['*.rest', '*.rst']
	'ruby':       ['*.rake', '*.rb']
	'rust':       ['*.rs']
	'scala':      ['*.scala']
	'shell':      ['*.bash', '*.fish', '*.ksh', '*.sh', '*.zsh']
	'sql':        ['*.sql']
	'swift':      ['*.swift']
	'text':       ['*.text', '*.txt']
	'toml':       ['*.toml']
	'typescript': ['*.ts', '*.tsx']
	'v':          ['*.v', '*.vsh']
	'yaml':       ['*.yaml', '*.yml']
	'zig':        ['*.zig']
}

// names are the names for --input, in alphabetical order.
pub const names = sorted_names()

fn sorted_names() []string {
	mut all := globs.keys()
	all.sort()
	return all
}

// input_list is a line for each name in names, with its globs: "cpp: *.c
// *.cc *.cpp".
pub fn input_list(indent string) string {
	return names.map('${indent}${it}: ' + globs[it].join(' ')).join('\n')
}

// for_name is the parser for a name in names.
pub fn for_name(name string) ?Parser {
	if name !in names {
		return none
	}
	return match name {
		'text' { Parser(TextParser{}) }
		'markdown' { Parser(MarkdownParser{}) }
		'html' { Parser(HtmlParser{}) }
		'rst' { Parser(RstParser{}) }
		else { code_parser(name) }
	}
}

fn code_parser(name string) Parser {
	return CodeParser{
		syntax: syntax_for(name)
	}
}

// hash_names are the languages that have "#" comments, other than Python.
const hash_names = ['cmake', 'crystal', 'dockerfile', 'elixir', 'julia', 'makefile', 'nim', 'perl',
	'r', 'ruby', 'shell', 'toml', 'yaml']

// syntax_for is the comment syntax of a programming language in names.
fn syntax_for(name string) CommentSyntax {
	if name in hash_names {
		return hash_syntax
	}
	return match name {
		'python' { python_syntax }
		'sql' { sql_syntax }
		'lua' { lua_syntax }
		'haskell', 'elm' { haskell_syntax }
		'v' { v_syntax }
		'dart' { dart_syntax }
		'kotlin' { kotlin_syntax }
		'javascript', 'typescript' { javascript_syntax }
		'swift' { swift_syntax }
		else { c_syntax }
	}
}

// name_for_path is the name of a file's input, from the globs. If more than
// one glob matches, the one with the most characters other than "*" is used,
// so "Dockerfile.txt" is a dockerfile.
pub fn name_for_path(path string) string {
	file := path.all_after_last('/').to_lower()
	mut name := 'text'
	mut best := -1
	for n, patterns in globs {
		for pattern in patterns {
			p := pattern.to_lower()
			literal := p.replace('*', '').len
			if literal > best && glob_match(p.runes(), file.runes()) {
				name, best = n, literal
			}
		}
	}
	return name
}

// glob_match is true if name matches pattern, in which "*" is any characters.
fn glob_match(pattern []rune, name []rune) bool {
	if pattern.len == 0 {
		return name.len == 0
	}
	if pattern[0] == `*` {
		for i in 0 .. name.len + 1 {
			if glob_match(pattern[1..], name[i..]) {
				return true
			}
		}
		return false
	}
	return name.len > 0 && pattern[0] == name[0] && glob_match(pattern[1..], name[1..])
}

// for_path chooses the parser for a file from its name or extension. Other
// files and stdin are plain text.
pub fn for_path(path string) Parser {
	return for_name(name_for_path(path)) or { Parser(TextParser{}) }
}
