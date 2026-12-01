module rules

import document

// Contractions is STE rule 4.2 (in part): don't use contractions. Write the
// words in full. The rest of the rule (don't leave out words) needs a person
// to check it.
pub struct Contractions {}

// Endings of contractions, after the apostrophe. "'s" is also the possessive,
// so it's only a contraction after the words in s_contractions.
const contraction_endings = ["n't", "'re", "'ve", "'ll", "'d", "'m"]

// The words in full for common contractions. Others are reported without
// them.
const expansions = {
	"aren't":    'are not'
	"can't":     'cannot'
	"couldn't":  'could not'
	"didn't":    'did not'
	"doesn't":   'does not'
	"don't":     'do not'
	"hadn't":    'had not'
	"hasn't":    'has not'
	"haven't":   'have not'
	"isn't":     'is not'
	"mustn't":   'must not'
	"shouldn't": 'should not'
	"wasn't":    'was not'
	"weren't":   'were not'
	"won't":     'will not'
	"wouldn't":  'would not'
	"it's":      'it is'
	"that's":    'that is'
	"there's":   'there is'
	"here's":    'here is'
	"what's":    'what is'
	"let's":     'let us'
	"i'm":       'I am'
	"you're":    'you are'
	"we're":     'we are'
	"they're":   'they are'
	"i'll":      'I will'
	"you'll":    'you will'
	"we'll":     'we will'
	"they'll":   'they will'
	"it'll":     'it will'
	"i've":      'I have'
	"you've":    'you have'
	"we've":     'we have'
	"they've":   'they have'
}

const s_contractions = ['it', 'that', 'there', 'here', 'what', 'let', 'he', 'she', 'who', 'where']

pub fn (r Contractions) id() string {
	return '4.2'
}

pub fn (r Contractions) check(doc document.Document, opts Options) []Problem {
	mut problems := []Problem{}
	for token in doc.tokens() {
		word := token.text.replace('’', "'")
		lower := word.to_lower()
		is_contraction := contraction_endings.any(lower.ends_with(it))
			|| (lower.ends_with("'s") && lower.all_before_last("'s") in s_contractions)
		if !is_contraction {
			continue
		}

		mut message := '"${token.text}" is a contraction'
		if full := expansions[lower] {
			message += ' (write "${match_case(full, word)}")'
		} else {
			message += ' (write the words in full)'
		}
		problems << Problem{
			rule:    r.id()
			line:    token.line
			col:     token.col
			message: message
		}
	}
	return problems
}

// match_case gives full the case of word: "Don't" is "Do not", and "DON'T"
// is "DO NOT".
fn match_case(full string, word string) string {
	if word.len > 1 && word.to_upper() == word {
		return full.to_upper()
	}
	if word.len > 0 && word[0].is_capital() {
		return full.capitalize()
	}
	return full
}
