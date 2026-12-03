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

// is_input is true if --input can be name: a name in names, or the extension
// of a file that has its own parser (such as "md" or "v").
pub fn is_input(name string) bool {
	ext := name.to_lower()
	return name in names || ext == 'txt' || for_extension(ext) !is TextParser
}

// for_input chooses the parser for a file: from input (the value of --input),
// or from the extension of path if input is empty. Code is read in the
// language of path's extension if input is "code".
pub fn for_input(input string, path string) Parser {
	ext := path.all_after_last('.').to_lower()
	if input == '' {
		return for_extension(ext)
	}
	if input == 'code' && ext in code_extensions {
		return Parser(CodeParser{
			language: ext
		})
	}
	return for_name(input) or { for_extension(input.to_lower()) }
}

// for_extension is the parser for the files with an extension, such as "md".
// Other files and stdin are plain text.
fn for_extension(ext string) Parser {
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
				Parser(CodeParser{
					language: ext
				})
			} else {
				Parser(TextParser{})
			}
		}
	}
}
