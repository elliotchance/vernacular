// Package rules has the checks. Each rule is an STE rule, with its number as
// its id (such as "5.1", or "GR-6" for a general recommendation). Like vsql,
// its file and its directory in tests/ are named after it:
// "std_5_1_sentence_length".
module rules

import dictionary
import document

// Problem is one place where the text breaks a rule.
pub struct Problem {
pub:
	rule     string
	line     int
	col      int
	message  string
	severity Severity
}

// Severity is how sure a rule is. An error always breaks the rule. A warning
// is from a rule that guesses (usually about grammar), so a person must
// decide.
pub enum Severity {
	error
	warning
}

// Mode is the kind of text. STE has different rules for procedures
// (instructions) and descriptions. With auto, each paragraph is a procedure if
// most of its sentences are instructions (see paragraph_mode).
pub enum Mode {
	auto
	procedure
	description
}

pub struct Options {
pub:
	mode Mode
	// The words that are known.
	words dictionary.Dictionary = dictionary.builtin()
	// Report words that aren't in the dictionary (rule 1.1).
	strict bool
	// The ids of rules that aren't checked.
	disabled []string
}

pub interface Rule {
	id() string
	check(doc document.Document, opts Options) []Problem
}

// all is every rule, in the order they're run.
pub fn all() []Rule {
	mut all_rules := []Rule{}
	all_rules << ApprovedWords{}
	all_rules << AmericanSpelling{}
	all_rules << NounClusters{}
	all_rules << VerbTenses{}
	all_rules << AuxiliaryVerbs{}
	all_rules << IngForms{}
	all_rules << ActiveVoice{}
	all_rules << Contractions{}
	all_rules << Articles{}
	all_rules << ProcedureSentenceLength{}
	all_rules << OneInstruction{}
	all_rules << Imperatives{}
	all_rules << Conditions{}
	all_rules << Notes{}
	all_rules << SafetyInstructions{}
	all_rules << Risks{}
	all_rules << DescriptionSentenceLength{}
	all_rules << ParagraphLength{}
	all_rules << Semicolons{}
	all_rules << PhrasalVerbs{}
	all_rules << That{}
	all_rules << LatinAbbreviations{}
	all_rules << InclusiveLanguage{}
	return all_rules
}

// check runs every rule and sorts the problems by where they are.
pub fn check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for rule in all() {
		if rule.id() !in opts.disabled {
			problems << rule.check(doc, opts)
		}
	}
	problems.sort_with_compare(fn (a &Problem, b &Problem) int {
		if a.line != b.line {
			return a.line - b.line
		}
		return a.col - b.col
	})
	return problems
}

// find is the rule with an id, ignoring case: "gr-6" is GR-6.
pub fn find(id string) ?Rule {
	for rule in all() {
		if rule.id().to_lower() == id.to_lower() {
			return rule
		}
	}
	return none
}

// test_prefix is the start of the names of the rule's file and its directory
// in tests/: "std_5_1_" for 5.1, and "std_gr_6_" for GR-6.
pub fn test_prefix(id string) string {
	return 'std_${id.to_lower().replace_each(['.', '_', '-', '_'])}_'
}

// match_case gives text the case of word: "Don't" and "do not" is "Do not",
// and "DON'T" and "do not" is "DO NOT".
fn match_case(text string, word string) string {
	if word.len > 1 && word.to_upper() == word {
		return text.to_upper()
	}
	if word.len > 0 && word[0].is_capital() {
		return text.capitalize()
	}
	return text
}

// quote_choices is "\"a\"" or "\"a\" or \"b\"", in the case of word.
fn quote_choices(choices []string, word string) string {
	return choices.map('"${match_case(it, word)}"').join(' or ')
}
