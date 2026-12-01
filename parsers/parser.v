// Package parsers turns input into a Document. There's one parser for each
// input format.
module parsers

import document

pub interface Parser {
	parse(src string) document.Document
}

// names are the parsers for --input.
pub const names = ['text', 'markdown', 'html', 'rst', 'asciidoc', 'code', 'notebook']

// for_name is the parser for a name in names.
pub fn for_name(name string) ?Parser {
	return match name {
		'text' { Parser(TextParser{}) }
		'markdown' { Parser(MarkdownParser{}) }
		'html' { Parser(HtmlParser{}) }
		'rst' { Parser(RstParser{}) }
		'asciidoc' { Parser(AsciidocParser{}) }
		'code' { Parser(CodeParser{}) }
		'notebook' { Parser(NotebookParser{}) }
		else { none }
	}
}

// code_extensions are the files of languages that have "//" and "/* */"
// comments, which the code parser reads.
const code_extensions = ['c', 'cc', 'cpp', 'cs', 'cxx', 'dart', 'go', 'h', 'hpp', 'java', 'js',
	'jsx', 'kt', 'kts', 'mjs', 'rs', 'scala', 'swift', 'ts', 'tsx', 'v', 'vsh', 'zig']

// syntax_for is the comment syntax of a file, from its extension or name.
fn syntax_for(path string) ?CommentSyntax {
	name := path.all_after_last('/').to_lower()
	ext := if name.contains('.') { name.all_after_last('.') } else { '' }
	if name in ['makefile', 'gnumakefile', 'dockerfile', 'containerfile']
		|| name.starts_with('dockerfile.') {
		return hash_syntax
	}
	if ext in code_extensions {
		return c_syntax
	}
	if ext in ['py', 'pyi', 'pyw'] {
		return python_syntax
	}
	if ext in hash_extensions {
		return hash_syntax
	}
	return match ext {
		'sql' { sql_syntax }
		'lua' { lua_syntax }
		'hs', 'elm' { haskell_syntax }
		else { none }
	}
}

// hash_extensions are the files of languages that have "#" comments, other
// than Python.
const hash_extensions = ['sh', 'bash', 'zsh', 'ksh', 'fish', 'rb', 'rake', 'pl', 'pm', 'yml', 'yaml',
	'toml', 'r', 'mk', 'cmake', 'ex', 'exs', 'cr', 'jl', 'nim']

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
		'adoc', 'asciidoc', 'asc' {
			Parser(AsciidocParser{})
		}
		'txt' {
			Parser(TextParser{})
		}
		'ipynb' {
			Parser(NotebookParser{})
		}
		else {
			if syntax := syntax_for(path) {
				Parser(CodeParser{
					syntax: syntax
				})
			} else {
				Parser(TextParser{})
			}
		}
	}
}
