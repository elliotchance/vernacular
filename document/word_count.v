module document

import encoding.utf8

// Words are counted for sentence length as STE rules 8.4 to 8.7 say. Each of
// these counts as one word:
//
// - Text in parentheses (8.5), which is also a sentence of its own (see
//   parentheses()). A sentence that is all in parentheses is counted as usual.
// - A number, together with its unit of measurement (8.6): "20 kg",
//   "10 °C", "10 degrees Celsius", "10 a.m.".
// - "No." and the number after it (8.6): "No. 1".
// - Quoted text (8.6), in quotation marks or in uppercase letters:
//   “Service Overview”, SHORT-CIRCUIT TEST.
// - Proper nouns, titles and headings (8.6), found as a run of capitalized
//   words that isn't at the start of the sentence: George Washington, Fault
//   Isolation.
// - Hyphenated words and abbreviations (8.6 and 8.7), which the parser already
//   keeps as one token.
//
// The items of a vertical list (8.4) are sentences of their own, so they're
// not counted here.
//
// Uppercase and capitalized words can only be told apart from the rest of the
// sentence if it has lowercase words, so a sentence that is all in uppercase
// (such as a warning) counts each word.

// unit_symbols are compared exactly, since case matters ("mA" isn't "MA").
const unit_symbols = ['mm', 'cm', 'm', 'km', 'ft', 'kg', 'g', 'mg', 'lb', 'lbs', 'oz', 'V', 'mV',
	'kV', 'A', 'mA', 'W', 'kW', 'Hz', 'kHz', 'MHz', 'GHz', 'Pa', 'kPa', 'MPa', 'psi', 'bar', 'N',
	'Nm', 's', 'ms', 'min', 'h', 'hr', 'L', 'l', 'ml', 'mL', 'rpm', 'K', 'Ω', 'a.m.', 'p.m.']

// unit_words are compared in lowercase.
const unit_words = ['millimeter', 'millimeters', 'centimeter', 'centimeters', 'meter', 'meters',
	'kilometer', 'kilometers', 'inch', 'inches', 'foot', 'feet', 'kilogram', 'kilograms', 'gram',
	'grams', 'pound', 'pounds', 'ounce', 'ounces', 'volt', 'volts', 'ampere', 'amperes', 'amp',
	'amps', 'watt', 'watts', 'ohm', 'ohms', 'hertz', 'second', 'seconds', 'minute', 'minutes',
	'hour', 'hours', 'liter', 'liters', 'degree', 'degrees', 'percent', 'newton', 'newtons']

// temperature_scales can follow "°" or "degrees".
const temperature_scales = ['C', 'F', 'Celsius', 'Fahrenheit']

// name_connectors can join capitalized words into one name: "United States of
// America", "Testing and Fault Isolation".
const name_connectors = ['of', 'and', 'for', 'the', 'in', 'on']

// word_count is the number of words in the sentence, not including its list
// items.
pub fn (s Sentence) word_count() int {
	return count_words(s.tokens)
}

// parentheses is the text in each pair of parentheses in the sentence, each
// as a sentence of its own (rule 8.5).
pub fn (s Sentence) parentheses() []Sentence {
	tokens := strip_parentheses(s.tokens)
	mut groups := []Sentence{}
	mut i := 0
	for i < tokens.len {
		if tokens[i].text == '(' {
			if end := closing_parenthesis(tokens, i) {
				inner := tokens[i + 1..end]
				if inner.any(it.is_word()) {
					groups << Sentence{
						tokens: inner
					}
				}
				i = end + 1
				continue
			}
		}
		i++
	}
	return groups
}

fn count_words(all []Token) int {
	tokens := strip_parentheses(all)
	has_lower := tokens.any(it.is_word() && has_lowercase(it.text))
	mut count := 0
	mut first := true
	mut i := 0
	for i < tokens.len {
		text := tokens[i].text

		if text == '(' {
			if end := closing_parenthesis(tokens, i) {
				if tokens[i + 1..end].any(it.is_word()) {
					count++
				}
				i = end + 1
				first = false
				continue
			}
		}

		if text == '“' || text == '"' {
			close := if text == '“' { '”' } else { '"' }
			if end := find_token(tokens, i + 1, close) {
				if tokens[i + 1..end].any(it.is_word()) {
					count++
				}
				i = end + 1
				first = false
				continue
			}
		}

		if !tokens[i].is_word() {
			i++
			continue
		}

		count++
		i = end_of_word(tokens, i, first, has_lower)
		first = false
	}
	return count
}

// end_of_word is the index after the word that starts at i, which can be more
// than one token.
fn end_of_word(tokens []Token, i int, first bool, has_lower bool) int {
	text := tokens[i].text
	next := fn [tokens] (j int) string {
		return if j < tokens.len { tokens[j].text } else { '' }
	}

	if is_number(text) {
		mut j := i + 1
		if next(j) == '°' {
			j++
			if next(j) in temperature_scales {
				j++
			}
		} else if next(j) == '%' {
			j++
		} else if next(j) in unit_symbols || next(j).to_lower() in unit_words {
			j++
			if next(j - 1).to_lower() in ['degree', 'degrees'] && next(j) in temperature_scales {
				j++
			}
		}
		return j
	}

	if text.to_lower() == 'no.' && is_number(next(i + 1)) {
		return i + 2
	}

	if has_lower && is_uppercase(text) {
		mut j := i + 1
		for is_uppercase(next(j)) {
			j++
		}
		return j
	}

	if has_lower && !first && is_capitalized(text) {
		mut j := i + 1
		for {
			if is_capitalized(next(j)) {
				j++
			} else if next(j) in name_connectors && is_capitalized(next(j + 1)) {
				j += 2
			} else {
				break
			}
		}
		return j
	}

	return i + 1
}

// strip_parentheses removes the parentheses around a sentence that is all in
// parentheses (and its punctuation after them), so that it's counted as a
// sentence and not as one word.
fn strip_parentheses(tokens []Token) []Token {
	if tokens.len > 0 && tokens[0].text == '(' {
		if end := closing_parenthesis(tokens, 0) {
			if !tokens[end + 1..].any(it.is_word()) {
				return tokens[1..end]
			}
		}
	}
	return tokens
}

// closing_parenthesis is the index of the ")" for the "(" at i.
fn closing_parenthesis(tokens []Token, i int) ?int {
	mut depth := 0
	for j in i .. tokens.len {
		if tokens[j].text == '(' {
			depth++
		} else if tokens[j].text == ')' {
			depth--
			if depth == 0 {
				return j
			}
		}
	}
	return none
}

fn find_token(tokens []Token, start int, text string) ?int {
	for j in start .. tokens.len {
		if tokens[j].text == text {
			return j
		}
	}
	return none
}

// is_unit is true for a unit of measurement: "kg", "mm", "volts".
pub fn is_unit(text string) bool {
	return text in unit_symbols || text.to_lower() in unit_words || text in ['°', '%']
}

// is_number is true for "10", "1.5" and "2,000".
pub fn is_number(text string) bool {
	if text == '' || !text[0].is_digit() {
		return false
	}
	return text.bytes().all(it.is_digit() || it == `.` || it == `,`)
}

// has_lowercase is true if text has a lowercase letter.
pub fn has_lowercase(text string) bool {
	return text.runes().any(is_lower(it))
}

// is_lower and is_upper are for letters only. V's utf8 module has no rune
// versions, so they compare the letter with its other case.
fn is_lower(r rune) bool {
	return utf8.is_letter(r) && utf8.to_upper(r.str()) != r.str()
}

fn is_upper(r rune) bool {
	return utf8.is_letter(r) && utf8.to_lower(r.str()) != r.str()
}

// is_uppercase is true for a word of two or more letters, all uppercase:
// "NASA", "SHORT-CIRCUIT".
pub fn is_uppercase(text string) bool {
	letters := text.runes().filter(utf8.is_letter(it))
	return letters.len >= 2 && letters.all(is_upper(it))
}

// is_capitalized is true for "George", but not "GEORGE" or "george".
pub fn is_capitalized(text string) bool {
	runes := text.runes()
	return runes.len > 1 && is_upper(runes[0]) && has_lowercase(text)
}
