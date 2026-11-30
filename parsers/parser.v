// Package parsers turns input into a Document. There's one parser for each
// input format.
module parsers

import document

pub interface Parser {
	parse(src string) document.Document
}

// for_path chooses the parser for a file from its extension. Only plain text
// is supported for now, so every file (and stdin) is plain text.
pub fn for_path(path string) Parser {
	return TextParser{}
}
