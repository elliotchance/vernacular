module parsers

// A doc comment in Go, V, Rust and many other languages starts with the name of
// what it documents: "close closes the file." The name is a noun there, even
// when it's also a verb ("close", "set") or ends with "-ing" ("recording").
// declaration.v finds the names that the line after a comment declares, so the
// code parser can quote the name at the start of the comment, like `code`.
//
// It doesn't parse any language. It finds the words that can be the name in the
// declarations of the languages that the code parser reads, and a comment's
// first word is only quoted when it's one of them.

// declaration_modifiers are the words before a declaration that aren't its
// name: "pub fn", "public static final", "export default async function".
const declaration_modifiers = split_words([
	'pub mut export default public private protected internal static',
	'final abstract async inline extern unsafe virtual override open',
	'sealed readonly declare fileprivate mutating nonmutating constexpr',
	'consteval volatile synchronized native transient suspend operator',
	'infix tailrec external lateinit lazy required convenience dynamic',
	'weak unowned partial explicit implicit data comptime threadlocal',
	'noinline shared __global',
])

// declaration_keywords are the words that a name comes after: "fn close",
// "class Pump", "const max_size".
const declaration_keywords = ['fn', 'func', 'fun', 'function', 'def', 'struct', 'enum', 'union',
	'interface', 'type', 'class', 'trait', 'impl', 'mod', 'module', 'namespace', 'object', 'protocol',
	'extension', 'record', 'const', 'let', 'var', 'val', 'macro_rules', 'macro', 'case', 'typealias',
	'actor']

// statement_keywords start a statement in a function, which doesn't declare a
// name: "return close(f)", "if ready {".
const statement_keywords = ['return', 'if', 'else', 'for', 'foreach', 'while', 'do', 'switch',
	'match', 'when', 'defer', 'go', 'break', 'continue', 'throw', 'try', 'catch', 'finally', 'goto',
	'assert', 'yield', 'await', 'delete', 'new', 'lock', 'select', 'spawn', 'loop', 'guard', 'using',
	'import', 'include', 'use', 'package', 'errdefer', 'raise']

// declaration_after is the names that the code after a comment declares. line
// is the last line of the comment (from 1), so the code is on the next line.
// Attributes and annotations ("@[heap]", "#[derive(Debug)]", "@Override",
// "[Serializable]", "template <typename T>") before it are skipped. A blank
// line means the comment isn't for the code after it.
fn declaration_after(src_lines []string, line int) []string {
	mut i := line
	for _ in 0 .. 5 {
		if i < 0 || i >= src_lines.len {
			return []
		}
		if !is_attribute_line(src_lines[i].trim_space()) {
			return declared_names(src_lines[i])
		}
		i++
	}
	return []
}

// is_attribute_line is true for a line that's only attributes or annotations,
// which come between a doc comment and what it documents.
fn is_attribute_line(s string) bool {
	if s.starts_with('@') || s.starts_with('#[') || s.starts_with('#![') {
		return true
	}
	// C# attributes ("[Serializable]") and V's old attributes ("[heap]").
	if s.starts_with('[') && s.ends_with(']') {
		return true
	}
	// A C++ template before a function or class.
	return s.starts_with('template') && s.contains('<') && !s.contains('(')
}

// declared_names is the words that can be the name that a line of code
// declares, such as "close" for "pub fn (mut f File) close() {", "Pump" for
// "public class Pump {" and "count" for "int count = 0;". A field can be "name
// Type" (Go, V) or "Type name" (C, Java), so both words are names.
fn declared_names(line string) []string {
	s := line.trim_space()
	if s == '' || s.starts_with('/') || s.starts_with('*') {
		return []
	}
	if s.starts_with('#define') {
		tokens := code_tokens(s['#define'.len..])
		return if tokens.len > 0 && is_identifier(tokens[0]) { [tokens[0]] } else { [] }
	}
	tokens := code_tokens(s)
	mut found := []string{}

	// The first word can be the name of a field, even when it's also a
	// modifier somewhere: "shared bool" (V), "open: boolean" (TypeScript).
	if is_identifier(tokens[0]) && !(tokens.len > 1 && tokens[1] in ['.', '(']) {
		found << tokens[0]
	}

	// The modifiers, such as "pub" and "public static", and "pub(crate)" or
	// "private(set)". A modifier is only a modifier before another word, so
	// "open" is a name in "fun open(" and "open() {".
	mut i := 0
	for i < tokens.len && tokens[i] in declaration_modifiers && is_modifier_at(tokens, i) {
		i++
		if i < tokens.len && tokens[i] == '(' {
			i = after_brackets(tokens, i, '(', ')')
		}
	}
	rest := tokens[i..]
	if rest.len == 0 || rest[0] in statement_keywords {
		return []
	}
	// A call ("close(f)", "close(f);", "close(f)!") or a method call
	// ("f.close()") is a statement, not a declaration. A function without a
	// keyword or a type before its name has something after its parameters:
	// "close() {", "Close() error", "close(): void;", "close() => ...". A call
	// has no modifiers, so "explicit File(int n);" is a constructor.
	paren := rest.index('(')
	equals := rest.index('=')
	mut is_function := paren > 0 && (equals < 0 || paren < equals)
	if is_function {
		name_at := if rest[paren - 1] == '>' {
			before_brackets(rest, paren - 1, '<', '>')
		} else {
			paren - 1
		}
		close_at := after_brackets(rest, paren, '(', ')')
		has_after := close_at < rest.len && (rest[close_at] in ['{', ':', '-', '=', '(', ',']
			|| (is_identifier(rest[close_at]) && rest[close_at] != 'or'))
		is_function = name_at >= 0 && (name_at == 0 || rest[name_at - 1] != '.')
			&& (name_at > 0 || has_after || i > 0)
	}
	if paren == 1 && !is_function {
		return []
	}

	// A keyword and the name after it: "fn close", "data class Pump", "case
	// north", "function* items", "macro_rules! name", a method's receiver ("fn
	// (f File) close", "func (f *File) Close") and generics ("fun <T> name").
	if rest[0] in declaration_keywords {
		mut k := 0
		for k < rest.len && (rest[k] in declaration_keywords
			|| (rest[k] in declaration_modifiers && is_modifier_at(rest, k))) {
			k++
		}
		for k < rest.len && rest[k] in ['*', '!'] {
			k++
		}
		if k < rest.len && rest[k] == '(' {
			k = after_brackets(rest, k, '(', ')')
		}
		if k < rest.len && rest[k] == '<' {
			k = after_brackets(rest, k, '<', '>')
		}
		if k < rest.len && is_identifier(rest[k]) {
			found << rest[k]
			// An extension function: "fun String.trimmed(".
			for k + 2 < rest.len && rest[k + 1] == '.' && is_identifier(rest[k + 2]) {
				k += 2
				found << rest[k]
			}
			// More names: "var a, b int", "const x, y = 1, 2".
			for k + 2 < rest.len && rest[k + 1] == ',' && is_identifier(rest[k + 2]) {
				k += 2
				found << rest[k]
			}
		}
	}

	// The first word: a field in Go or V ("name string", "a, b int"), an enum
	// value ("north,", "RED = 1,") or a property ("name: string").
	if is_identifier(rest[0]) && !(rest.len > 1 && rest[1] in ['.', '(']) {
		found << rest[0]
		mut k := 0
		for k + 2 < rest.len && rest[k + 1] == ',' && is_identifier(rest[k + 2]) {
			k += 2
			found << rest[k]
		}
	}

	// The word before the first "(", for a function or method without a
	// keyword: "int count(void)", "public void close()", "close() {",
	// "List<T> items<T>(". It's not a function if "=" comes first.
	if is_function {
		mut k := paren - 1
		if rest[k] == '>' {
			k = before_brackets(rest, k, '<', '>')
		}
		if k >= 0 && is_identifier(rest[k]) {
			found << rest[k]
		}
	}

	// The word before the end of a field or variable in C, C++, C#, Java and
	// Dart: "int count;", "char *name = NULL;", "int values[10];", "string
	// Name { get; set; }", "String? label;".
	for k, token in rest {
		// "::" is part of a name ("std::size_t").
		if token == ':' && ((k + 1 < rest.len && rest[k + 1] == ':')
			|| (k > 0 && rest[k - 1] == ':')) {
			continue
		}
		if token in ['=', ';', '{', '[', ':', ','] {
			mut j := k - 1
			for j >= 0 && rest[j] in ['?', '!'] {
				j--
			}
			if j >= 0 && is_identifier(rest[j]) {
				found << rest[j]
			}
			break
		}
	}

	mut unique := []string{}
	for name in found {
		if name !in unique {
			unique << name
		}
	}
	return unique
}

// split_words is the words of lines, which are separated by spaces.
fn split_words(lines []string) []string {
	mut all := []string{}
	for line in lines {
		all << line.split(' ')
	}
	return all
}

// is_modifier_at is true if the modifier at i is followed by a word (another
// modifier, a keyword, a type or a name). "pub(crate)" and "private(set)" are
// also modifiers, but "open(" is the name of a function.
fn is_modifier_at(tokens []string, i int) bool {
	if i + 1 >= tokens.len {
		return false
	}
	next := tokens[i + 1]
	if next == '(' {
		return tokens[i] in ['pub', 'private', 'public', 'internal']
	}
	return is_identifier(next)
}

// code_tokens splits a line of code into words (identifiers and numbers) and
// other characters. A string is one token, and a "//" comment ends the line.
fn code_tokens(s string) []string {
	runes := s.runes()
	mut tokens := []string{}
	mut i := 0
	for i < runes.len {
		r := runes[i]
		if r in [` `, `\t`, `\r`] {
			i++
			continue
		}
		if r == `/` && i + 1 < runes.len && runes[i + 1] in [`/`, `*`] {
			break
		}
		if is_identifier_rune(r) {
			mut j := i
			for j < runes.len && is_identifier_rune(runes[j]) {
				j++
			}
			tokens << runes[i..j].string()
			i = j
			continue
		}
		if r in [`"`, `'`, `\``] {
			mut j := i + 1
			for j < runes.len && runes[j] != r {
				if runes[j] == `\\` {
					j++
				}
				j++
			}
			tokens << runes[i..j].string()
			i = j + 1
			continue
		}
		tokens << r.str()
		i++
	}
	return tokens
}

fn is_identifier_rune(r rune) bool {
	return (r >= `a` && r <= `z`) || (r >= `A` && r <= `Z`) || (r >= `0` && r <= `9`)
		|| r == `_` || r == `$`
}

// is_identifier is true for a word that can be a name: not a number, a string
// or punctuation.
fn is_identifier(s string) bool {
	if s.len == 0 || (s[0] >= `0` && s[0] <= `9`) {
		return false
	}
	return s.runes().all(is_identifier_rune(it))
}

// after_brackets is the index after the bracket that closes the one at i.
fn after_brackets(tokens []string, i int, open string, close string) int {
	mut depth := 0
	for k in i .. tokens.len {
		if tokens[k] == open {
			depth++
		} else if tokens[k] == close {
			depth--
			if depth == 0 {
				return k + 1
			}
		}
	}
	return tokens.len
}

// before_brackets is the index before the bracket that opens the one at i.
fn before_brackets(tokens []string, i int, open string, close string) int {
	mut depth := 0
	for k := i; k >= 0; k-- {
		if tokens[k] == close {
			depth++
		} else if tokens[k] == open {
			depth--
			if depth == 0 {
				return k - 1
			}
		}
	}
	return -1
}

// quote_declared_name adds the start of a comment's first line, from i, with
// the name that it starts with quoted (see declaration.v). The name can come
// after "A", "An" or "The" ("A Pump is ..."), and can end with "()" ("close()
// closes ..."). It isn't quoted before an article ("close the file"), where
// it's a verb. It returns where the rest of the line starts, which is i if the
// line doesn't start with one of declared.
fn quote_declared_name(mut t Text, line Text, i int, declared []string) int {
	runes := line.runes
	mut starts := [i]
	for article in ['A ', 'An ', 'The '] {
		if has_runes_at(runes, i, article) {
			starts << i + article.len
		}
	}
	for start in starts {
		for name in declared {
			if !has_runes_at(runes, start, name) {
				continue
			}
			mut end := start + name.runes().len
			if end < runes.len && is_identifier_rune(runes[end]) {
				continue
			}
			if has_runes_at(runes, end, '()') {
				end += 2
			}
			// "cleanup the files" is an instruction that uses the name as a
			// verb. The name of a subject comes before its verb ("cleanup
			// removes the files"), not before an article.
			if next_word(runes, end).to_lower() in instruction_objects {
				continue
			}
			for k in i .. start {
				t.add(runes[k], line.lines[k], line.cols[k])
			}
			t.add(`"`, line.lines[start], line.cols[start])
			for k in start .. end {
				t.add(runes[k], line.lines[k], line.cols[k])
			}
			t.add(`"`, line.lines[end - 1], line.cols[end - 1])
			return end
		}
	}
	return i
}

// instruction_objects are the words after a verb that starts an instruction:
// "close the file", "cleanup all files".
const instruction_objects = ['the', 'a', 'an', 'each', 'all', 'this', 'these', 'that', 'those',
	'it', 'them', 'every', 'any']

// next_word is the word after the spaces from i.
fn next_word(runes []rune, i int) string {
	mut j := i
	for j < runes.len && runes[j] == ` ` {
		j++
	}
	mut k := j
	for k < runes.len && is_identifier_rune(runes[k]) {
		k++
	}
	return runes[j..k].string()
}

// has_runes_at is true if runes has s at i.
fn has_runes_at(runes []rune, i int, s string) bool {
	want := s.runes()
	if i + want.len > runes.len {
		return false
	}
	for k, r in want {
		if runes[i + k] != r {
			return false
		}
	}
	return true
}
