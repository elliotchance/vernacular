// Package parsers turns input into a Document. There's one parser for each
// input format.
module parsers

import document

pub interface Parser {
	parse(src string) document.Document
}

// names are the parsers for --input.
pub const names = ['text', 'markdown', 'html', 'rst', 'code']

// for_name is the parser for a name in names.
pub fn for_name(name string) ?Parser {
	return match name {
		'text' { Parser(TextParser{}) }
		'markdown' { Parser(MarkdownParser{}) }
		'html' { Parser(HtmlParser{}) }
		'rst' { Parser(RstParser{}) }
		'code' { Parser(CodeParser{}) }
		else { none }
	}
}

// code_extensions are the files of languages that have "//" and "/* */"
// comments, which the code parser reads.
const code_extensions = ['c', 'cc', 'cpp', 'cs', 'cxx', 'dart', 'go', 'h', 'hpp', 'java', 'js',
	'jsx', 'kt', 'kts', 'mjs', 'rs', 'scala', 'swift', 'ts', 'tsx', 'v', 'vsh', 'zig']

// for_path chooses the parser for a file from its extension. Other files and
// stdin are plain text.
pub fn for_path(path string) Parser {
	ext := path.all_after_last('.').to_lower()
	return match ext {
		'md', 'markdown', 'mdown', 'mkd' {
			Parser(MarkdownParser{})
		}
		'html', 'htm', 'xhtml' {
			Parser(HtmlParser{})
		}
		'rst', 'rest' {
			Parser(RstParser{})
		}
		'txt' {
			Parser(TextParser{})
		}
		else {
			if ext in code_extensions {
				Parser(CodeParser{})
			} else {
				Parser(TextParser{})
			}
		}
	}
}
