// Package parsers turns input into a Document. There's one parser for each
// input format.
module parsers

import document

pub interface Parser {
	parse(src string) document.Document
}

// names are the names for --input, in alphabetical order: a format, or a
// programming language. Each language is read by the code parser, so that a
// language can get rules of its own later.
pub const names = ['cpp', 'csharp', 'dart', 'go', 'html', 'java', 'javascript', 'kotlin', 'markdown',
	'rst', 'rust', 'scala', 'swift', 'text', 'typescript', 'v', 'zig']

// extensions are the names of files, from their extension (ignoring case). A
// file with another extension, or none, is text. One name can be the input
// of several extensions: C is read as C++.
const extensions = {
	'c':        'cpp'
	'cc':       'cpp'
	'cpp':      'cpp'
	'cs':       'csharp'
	'cxx':      'cpp'
	'dart':     'dart'
	'go':       'go'
	'h':        'cpp'
	'hpp':      'cpp'
	'htm':      'html'
	'html':     'html'
	'java':     'java'
	'js':       'javascript'
	'jsx':      'javascript'
	'kt':       'kotlin'
	'kts':      'kotlin'
	'markdown': 'markdown'
	'md':       'markdown'
	'mdown':    'markdown'
	'mjs':      'javascript'
	'mkd':      'markdown'
	'rest':     'rst'
	'rs':       'rust'
	'rst':      'rst'
	'scala':    'scala'
	'swift':    'swift'
	'text':     'text'
	'ts':       'typescript'
	'tsx':      'typescript'
	'txt':      'text'
	'v':        'v'
	'vsh':      'v'
	'xhtml':    'html'
	'zig':      'zig'
}

// input_list is a line for each name in names, with the extensions that have
// it: "cpp: .c .cc .cpp".
pub fn input_list(indent string) string {
	mut lines := []string{}
	for name in names {
		mut exts := extensions.keys().filter(extensions[it] == name)
		exts.sort()
		lines << '${indent}${name}: .' + exts.join(' .')
	}
	return lines.join('\n')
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
		else { Parser(CodeParser{}) }
	}
}

// name_for_path is the name of a file's input, from its extension.
pub fn name_for_path(path string) string {
	file := path.all_after_last('/')
	if !file.contains('.') {
		return 'text'
	}
	return extensions[file.all_after_last('.').to_lower()] or { 'text' }
}

// for_path chooses the parser for a file from its extension. Other files and
// stdin are plain text.
pub fn for_path(path string) Parser {
	return for_name(name_for_path(path)) or { Parser(TextParser{}) }
}
