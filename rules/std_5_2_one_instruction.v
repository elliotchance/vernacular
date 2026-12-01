module rules

import document

// OneInstruction is STE rule 5.2: write only one instruction in each sentence,
// unless two or more actions occur at the same time. In a procedure, it
// reports a second verb in the imperative form after "and" or "then": "Set the
// switch to ON and release the TEST switch".
//
// Two verbs together ("Remove and discard the seal") are one action, so they
// aren't reported. Actions that occur at the same time ("Hold the panel and
// install the fastener") can't be told apart, so these are warnings.
pub struct OneInstruction {}

// Words that start a clause that isn't an instruction: "Make sure that it
// turns and stops".
const clause_words = ['that', 'which', 'who', 'if', 'when', 'until', 'while', 'because', 'so',
	'unless', 'before', 'after']

pub fn (r OneInstruction) id() string {
	return '5.2'
}

pub fn (r OneInstruction) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for paragraph in doc.paragraphs {
		if paragraph_mode(paragraph, opts) != .procedure || is_safety_instruction(paragraph) {
			continue
		}
		for tags in tagged_steps(paragraph, opts) {
			start := instruction_start(tags)
			if start < 0 {
				continue
			}
			mut reported := -1
			for j in start + 2 .. tags.len {
				if tags[j].word in clause_words {
					break
				}
				if tags[j].word !in ['and', 'then'] {
					continue
				}
				mut k := j + 1
				for k < tags.len
					&& (tags[k].pos in [.adverb, .punctuation] || tags[k].word == 'then') {
					k++
				}
				if k < tags.len && k != reported && tags[k].pos == .verb && tags[k].is_base {
					reported = k
					verb := tags[k].token.text
					message := '"${verb}" starts a second instruction (write it in a different step, unless the actions occur at the same time)'
					problems << warning(r.id(), tags[k], message)
				}
			}
		}
	}
	return problems
}
