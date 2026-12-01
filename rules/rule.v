// Package rules has the checks. Each rule is an STE rule, with its number as
// its id (such as "5.1"). Like vsql, its file and its directory in tests/ are
// named after it: "std_5_1_sentence_length".
module rules

import document

// Problem is one place where the text breaks a rule.
pub struct Problem {
pub:
	rule    string
	line    int
	col     int
	message string
}

// Mode is the kind of text. STE has different limits for procedures
// (instructions) and descriptions.
pub enum Mode {
	procedure
	description
}

pub struct Options {
pub:
	mode Mode
}

pub interface Rule {
	id() string
	check(doc document.Document, opts Options) []Problem
}

// all is every rule, in the order they're run.
pub fn all() []Rule {
	return [Rule(Contractions{}), ProcedureSentenceLength{}, DescriptionSentenceLength{},
		ParagraphLength{}, Semicolons{}]
}

// check runs every rule and sorts the problems by where they are.
pub fn check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for rule in all() {
		problems << rule.check(doc, opts)
	}
	problems.sort_with_compare(fn (a &Problem, b &Problem) int {
		if a.line != b.line {
			return a.line - b.line
		}
		return a.col - b.col
	})
	return problems
}
