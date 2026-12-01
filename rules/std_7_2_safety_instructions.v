module rules

import document

// SafetyInstructions is STE rule 7.2: start a safety instruction ("WARNING:",
// "CAUTION:" or "DANGER:") with a clear and accurate command or condition. It
// reports a safety instruction whose first sentence doesn't start with a verb
// in the imperative form ("DO NOT SWALLOW THE SOLVENT") or a condition ("WHILE
// YOU USE THE SPRAY PAINT, ..."). It's a warning.
pub struct SafetyInstructions {}

pub fn (r SafetyInstructions) id() string {
	return '7.2'
}

pub fn (r SafetyInstructions) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for paragraph in doc.paragraphs {
		if !is_safety_instruction(paragraph) {
			continue
		}
		all_steps := tagged_steps(paragraph, opts)
		if all_steps.len == 0 || all_steps[0].len < 3 {
			continue
		}
		tags := all_steps[0]
		first := tags[2]
		if instruction_start(tags) >= 0 || first.word in condition_words {
			continue
		}
		message := 'start a safety instruction with a command or a condition, not "${first.token.text}"'
		problems << warning(r.id(), first, message)
	}
	return problems
}
