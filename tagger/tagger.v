// Package tagger guesses the part of speech of each word in a sentence, for
// the rules about grammar. It doesn't parse sentences, so it can be wrong:
// rules that use it report warnings.
//
// Each word is tagged by the first of these that knows it:
//
// 1. The function words of English (articles, pronouns, prepositions,
//    conjunctions and auxiliary verbs), which are listed here.
// 2. The dictionary, which has the part of speech of each word it knows.
// 3. Common verbs in procedures and descriptions, which are listed here, and
//    their forms: "remove", "removes", "removed".
// 4. The word's ending: "-ly" is an adverb, "-ing" and "-ed" are verb forms,
//    "-tion" is a noun and "-able" is an adjective.
//
// Then the words around a word can change its tag. A verb after an article
// or an adjective is a noun ("the seal"), or an adjective if it's a past
// participle ("the adjusted linkage"). A verb after another verb or a
// preposition is a noun ("remove seals", "with care").
//
// Last, a phrase that the dictionary has as a noun ("sealing surface | tn") is
// one noun: each of its words is a noun that the dictionary has, so "sealing"
// isn't an "-ing" form of a verb there.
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
	// The word is the base form of a verb, which is also the imperative:
	// "remove", "set". Not "removes" or "removed".
	is_base bool
	// The word is in a phrase that the dictionary has as a noun (n or tn), such
	// as "sealing surface". The phrase is one noun.
	in_phrase bool
	// The word is in such a phrase, after its first word.
	continues_phrase bool
}

const number_words = words([
	'one two three four five six seven eight nine ten eleven twelve twenty',
	'hundred thousand first second third fourth fifth',
])

const be_forms = ['am', 'is', 'are', 'was', 'were', 'be', 'been', 'being']
const have_forms = ['have', 'has', 'had', 'having']
const modals = ['can', 'cannot', 'could', 'may', 'might', 'must', 'shall', 'should', 'will', 'would']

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

// Common verbs in procedures and descriptions, in their base form. These are
// for guessing parts of speech, and are not a list of approved verbs.
const common_verbs = words([
	'adjust align apply assemble attach bend blow break calibrate cause change',
	'charge check clean close come connect contain continue control cool cover',
	'cut decrease deflate disassemble discard disconnect do drain drill drive',
	'dry energize de-energize engage examine extend fill find fit flow flush',
	'get give go grip heat hold identify increase inflate inspect install',
	'isolate keep let lift loosen lower lubricate make measure monitor mount',
	'move obey occur open operate paint prevent protect pull push put read',
	'receive record refer release remove repair replace reset retract return',
	'rotate seal secure send set show slide start stay stop supply tag test',
	'tighten torque touch turn twist use wait wipe write',
])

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
	mut tags := tokens.map(tag_token(it, words))
	for i in 1 .. tags.len {
		tags[i] = in_context(tags[i], tags[i - 1])
	}

	mut i := 0
	for i < tags.len {
		n := noun_phrase_at(tokens, i, words)
		if n < 2 {
			i++
			continue
		}
		for k in i .. i + n {
			tags[k] = Tag{
				...tags[k]
				pos:              .noun
				in_dictionary:    true
				is_base:          false
				in_phrase:        true
				continues_phrase: k > i
			}
		}
		i += n
	}
	return tags
}

// noun_phrase_at is the number of words in the longest phrase that starts at
// tokens[i], that the dictionary has as a noun (n or tn), or 0 if there isn't
// one.
fn noun_phrase_at(tokens []document.Token, i int, words dictionary.Dictionary) int {
	mut n := words.longest_phrase
	if n > tokens.len - i {
		n = tokens.len - i
	}
	for ; n > 1; n-- {
		phrase := tokens[i..i + n]
		if !phrase.all(it.is_word()) {
			continue
		}
		form := phrase.map(it.text.to_lower().replace('’', "'")).join(' ')
		if entry := words.lookup(form) {
			if entry.part_of_speech in ['n', 'tn'] {
				return n
			}
		}
	}
	return 0
}

// in_context is t, changed by the word before it.
fn in_context(t Tag, before Tag) Tag {
	if t.pos != .verb || t.aux != .none || t.in_dictionary {
		return t
	}
	after_modifier := (before.pos == .determiner && before.word != 'that')
		|| before.pos == .adjective
	after_verb := (before.pos == .preposition && before.word != 'to')
		|| (before.pos == .verb && before.aux == .none)
	if after_modifier {
		pos := if t.is_participle { Pos.adjective } else { Pos.noun }
		return Tag{
			...t
			pos:     pos
			is_base: false
		}
	}
	if after_verb && !t.is_ing && !t.is_participle {
		return Tag{
			...t
			pos:     .noun
			is_base: false
		}
	}
	return t
}

fn tag_token(token document.Token, words dictionary.Dictionary) Tag {
	word := token.text.to_lower().replace('’', "'")
	is_participle := looks_like_participle(word)
	is_ing := looks_like_ing(word)
	entry := words.lookup(word)
	in_dictionary := entry != none

	mut pos := Pos.unknown
	mut aux := Aux.none
	mut is_base := false
	if !token.is_word() {
		pos = .punctuation
	} else if document.is_number(word) || word in number_words {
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
		is_base = pos == .verb && !is_ing && !word.ends_with('ed') && !is_third_person(word)
	} else if base := verb_base(word) {
		pos = .verb
		is_base = base == word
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
		is_base:       is_base
	}
}

// verb_base is the base form of a word that is a form of a common verb:
// "removes", "removed" and "removing" are "remove".
fn verb_base(word string) ?string {
	if word in common_verbs {
		return word
	}
	for ending in ['ies', 'ied'] {
		if word.ends_with(ending) && word.all_before_last(ending) + 'y' in common_verbs {
			return word.all_before_last(ending) + 'y'
		}
	}
	for ending in ['es', 's', 'ed', 'd', 'ing'] {
		if !word.ends_with(ending) {
			continue
		}
		stem := word[..word.len - ending.len]
		if stem in common_verbs {
			return stem
		}
		// "stopped", "cutting"
		if stem.len > 2 && stem[stem.len - 1] == stem[stem.len - 2]
			&& stem[..stem.len - 1] in common_verbs {
			return stem[..stem.len - 1]
		}
		// "closing"
		if ending == 'ing' && stem + 'e' in common_verbs {
			return stem + 'e'
		}
	}
	return none
}

// is_third_person is true for "removes", but not "discuss".
fn is_third_person(word string) bool {
	return word.len > 3 && word.ends_with('s') && !word.ends_with('ss')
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
	if t.is_base {
		s += '+base'
	}
	if t.in_phrase {
		s += '+phrase'
	}
	return s
}
