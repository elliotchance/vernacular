// Package tagger guesses the part of speech of each word in a sentence, for
// the rules about grammar. It doesn't parse sentences, so it can be wrong:
// rules that use it report warnings.
//
// Each word is tagged by the first of these that knows it:
//
// 1. The function words of English (articles, pronouns, prepositions,
//    conjunctions and auxiliary verbs), which are listed here.
// 2. The dictionary, which has the part of speech of each word it knows.
// 3. The word's ending: "-ly" is an adverb, "-ing" and "-ed" are verb forms,
//    "-tion" is a noun and "-able" is an adjective.
module tagger

import dictionary
import document

pub enum Pos {
	unknown
	noun
	verb
	adjective
	adverb
	preposition
	conjunction
	pronoun
	determiner
	number
	punctuation
}

// Aux is the kind of auxiliary verb, which helps to make tenses and the
// passive voice.
pub enum Aux {
	none
	be    // am, is, are, was, were, be, been, being
	have  // have, has, had, having
	modal // can, must, will, ...
}

pub struct Tag {
pub:
	token document.Token
	// The word in lowercase, with "’" as "'".
	word string
	pos  Pos
	aux  Aux
	// The word looks like a past participle: "adjusted", "given". It can
	// still be an adjective, as the dictionary says for "damaged".
	is_participle bool
	// The word is the "-ing" form of a verb: "adjusting". It can still be a
	// noun or an adjective, as the dictionary says for "opening".
	is_ing bool
	// The dictionary has the word (approved or not).
	in_dictionary bool
}

const be_forms = ['am', 'is', 'are', 'was', 'were', 'be', 'been', 'being']
const have_forms = ['have', 'has', 'had', 'having']
const modals = ['can', 'could', 'may', 'might', 'must', 'shall', 'should', 'will', 'would']

const determiners = words([
	'a an the this that these those each every all some any no its their his',
	'her our your my both either neither another other more most less much',
	'many few',
])

const pronouns = words([
	'i you he she it we they me him us them itself themselves yourself',
	'something anything nothing everything someone anyone everyone which who',
	'what',
])

const prepositions = words([
	'about above across after against along among around at before behind',
	'below between by during for from in into near of off on onto out over',
	'through to under until up with within without',
])

const conjunctions = ['and', 'or', 'but', 'if', 'when', 'while', 'because', 'although', 'so', 'than',
	'then', 'whether', 'unless']

const adverbs = words([
	'not also only always never already again still too very now often fully',
	'almost immediately just even',
])

// Past participles that don't end in "-ed".
const irregular_participles = words([
	'been begun bent bound broken brought built caught chosen come cut done',
	'drawn driven fallen fed felt fit flown found frozen given gone gotten',
	'got ground grown held hidden hit hung kept known laid led left lent let',
	'lit lost made meant met paid put read ridden risen run said seen sent',
	'set shaken shown shut sold spent split spoken spread stolen struck stuck',
	'taken taught thought thrown told torn understood withdrawn worn wound',
	'written',
])

// Words that end in "-ed" but aren't past participles.
const not_participles = words([
	'bed red shed need feed seed speed bleed proceed exceed succeed embed',
	'hundred sacred kindred naked wicked rugged aged',
])

// Words that end in "-ing" but aren't the "-ing" form of a verb.
const not_ing_forms = words([
	'bring ceiling during evening king morning ring sing spring sting string',
	'swing thing things wing something anything nothing everything',
])

// The "-ing" words that STE approves as nouns (rule 3.5 lists them), and
// common technical nouns that end in "-ing" (rule 1.5 permits technical nouns).
const ing_nouns = words([
	'lighting opening routing servicing bearing bushing casing clothing',
	'coating coupling drawing fairing fitting housing lining marking mounting',
	'packing piping plating reading setting shielding tubing wiring',
])
const ing_adjectives = ['mating', 'missing', 'remaining']

const noun_endings = ['tion', 'sion', 'ment', 'ness', 'ity', 'ance', 'ence', 'ship']
const adjective_endings = ['able', 'ible', 'ous', 'ive', 'ful', 'less', 'ical']

// words is the words in each line, separated by spaces.
fn words(lines []string) []string {
	mut all := []string{}
	for line in lines {
		all << line.split(' ')
	}
	return all
}

// tag guesses the part of speech of each token in a sentence.
pub fn tag(tokens []document.Token, words dictionary.Dictionary) []Tag {
	return tokens.map(tag_token(it, words))
}

fn tag_token(token document.Token, words dictionary.Dictionary) Tag {
	word := token.text.to_lower().replace('’', "'")
	is_participle := looks_like_participle(word)
	is_ing := looks_like_ing(word)
	entry := words.lookup(word)
	in_dictionary := entry != none

	mut pos := Pos.unknown
	mut aux := Aux.none
	if !token.is_word() {
		pos = .punctuation
	} else if document.is_number(word) {
		pos = .number
	} else if word in be_forms {
		pos, aux = .verb, .be
	} else if word in have_forms {
		pos, aux = .verb, .have
	} else if word in modals {
		pos, aux = .verb, .modal
	} else if word in determiners {
		pos = .determiner
	} else if word in pronouns {
		pos = .pronoun
	} else if word in prepositions {
		pos = .preposition
	} else if word in conjunctions {
		pos = .conjunction
	} else if word in adverbs {
		pos = .adverb
	} else if word in ing_nouns {
		pos = .noun
	} else if word in ing_adjectives {
		pos = .adjective
	} else if e := entry {
		pos = from_dictionary(e.part_of_speech)
	} else {
		pos = from_ending(word, is_participle, is_ing)
	}

	return Tag{
		token:         token
		word:          word
		pos:           pos
		aux:           aux
		is_participle: is_participle
		is_ing:        is_ing
		in_dictionary: in_dictionary
	}
}

fn from_dictionary(part_of_speech string) Pos {
	return match part_of_speech {
		'n', 'tn' { .noun }
		'v', 'tv' { .verb }
		'adj' { .adjective }
		'adv' { .adverb }
		'prep' { .preposition }
		'conj' { .conjunction }
		'pron' { .pronoun }
		'art' { .determiner }
		else { .unknown }
	}
}

fn from_ending(word string, is_participle bool, is_ing bool) Pos {
	if is_participle || is_ing {
		return .verb
	}
	if word.len > 4 && word.ends_with('ly') {
		return .adverb
	}
	if noun_endings.any(word.len > it.len + 2 && word.ends_with(it)) {
		return .noun
	}
	if adjective_endings.any(word.len > it.len + 2 && word.ends_with(it)) {
		return .adjective
	}
	return .unknown
}

fn looks_like_participle(word string) bool {
	if word in irregular_participles {
		return true
	}
	return word.len >= 4 && word.ends_with('ed') && !word.contains('-')
		&& word.bytes().all(it.is_letter()) && word !in not_participles
}

fn looks_like_ing(word string) bool {
	return word.len >= 5 && word.ends_with('ing') && word.bytes().all(it.is_letter())
		&& word !in not_ing_forms
}

// str is "word/pos", with "+aux", "+participle" and "+ing" when they're set:
// "is/verb+be", "adjusted/verb+participle".
pub fn (t Tag) str() string {
	mut s := '${t.token.text}/${t.pos}'
	if t.aux != .none {
		s += '+${t.aux}'
	}
	if t.is_participle {
		s += '+participle'
	}
	if t.is_ing {
		s += '+ing'
	}
	return s
}
