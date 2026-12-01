module rules

import document

// Risks is STE rule 7.3: give an explanation to show the risk or the possible
// result of a safety instruction. It reports a safety instruction ("WARNING:",
// "CAUTION:" or "DANGER:") that has only one sentence, unless that sentence
// says what can occur ("cause", "injury", "damage", "risk"). It's a warning.
pub struct Risks {}

// Words that show a risk or a possible result.
const risk_words = ['cause', 'causes', 'injury', 'injuries', 'damage', 'death', 'risk', 'occur',
	'occurs', 'because']

pub fn (r Risks) id() string {
	return '7.3'
}

pub fn (r Risks) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for paragraph in doc.paragraphs {
		if !is_safety_instruction(paragraph) {
			continue
		}
		all_steps := steps(paragraph)
		if all_steps.len != 1 || all_steps[0].any(it.text.to_lower() in risk_words) {
			continue
		}
		first := all_steps[0][0]
		message := 'give the risk or the possible result in the safety instruction ("... CAN CAUSE INJURY")'
		problems << Problem{
			rule:     r.id()
			line:     first.line
			col:      first.col
			message:  message
			severity: .warning
		}
	}
	return problems
}
