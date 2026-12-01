module rules

import document
import tagger

// That is STE general recommendation GR-1: use the conjunction "that" after
// verbs such as "make sure", "show" and "recommend", so that the reader knows
// where the subordinate clause starts. It reports:
//
// - "make sure" without "that": "Make sure the valve is open". This is an
//   error.
// - "recommend" before "you", "we" or "they": "The manufacturer recommends you
//   prepare the mixture". This is a warning.
// - "show" before a noun and a verb: "The gauge shows the reservoir is full".
//   "The gauge shows the pressure" has no clause, so it isn't reported. This
//   is a warning.
pub struct That {}

pub fn (r That) id() string {
	return 'GR-1'
}

pub fn (r That) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for tags in tagged_sentences(doc, opts) {
		for i, t in tags {
			if i + 1 >= tags.len {
				break
			}
			next := tags[i + 1]
			if t.word in ['make', 'makes', 'made', 'making'] && next.word == 'sure' {
				clause := i + 2
				if clause < tags.len && tags[clause].token.is_word()
					&& tags[clause].word !in ['that', 'of', 'to'] {
					problems << r.problem(tags, i, i + 1, .error)
				}
			} else if t.word in ['recommend', 'recommends', 'recommended']
				&& next.word in ['you', 'we', 'they'] {
				problems << r.problem(tags, i, i, .warning)
			} else if t.word in ['show', 'shows', 'showed', 'shown'] && starts_clause(tags, i + 1) {
				problems << r.problem(tags, i, i, .warning)
			}
		}
	}
	return problems
}

// problem is for the verb tags[from..to], which "that" must follow.
fn (r That) problem(tags []tagger.Tag, from int, to int, severity Severity) Problem {
	verb := span(tags, from, to)
	next := tags[to + 1].token.text
	return Problem{
		rule:     r.id()
		line:     tags[to + 1].token.line
		col:      tags[to + 1].token.col
		message:  'use "that" after "${verb}" (write "${verb} that ${next} ...")'
		severity: severity
	}
}

// starts_clause is true if the tags at i are a noun phrase (an article or
// determiner, then nouns or adjectives) and then a verb: "the reservoir is".
fn starts_clause(tags []tagger.Tag, i int) bool {
	if i >= tags.len || tags[i].pos != .determiner || tags[i].word == 'that' {
		return false
	}
	end := cluster_end(tags, i + 1)
	if end == i + 1 || end >= tags.len {
		return false
	}
	verb := tags[end]
	return verb.aux in [.be, .modal] || (verb.pos == .verb && !verb.is_ing && !verb.is_base)
}
