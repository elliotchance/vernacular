# vernacular 💬

vernacular checks that text follows
[Simplified Technical English](https://www.asd-ste100.org) (ASD-STE100), the
controlled language for technical documentation.

> [!NOTE]
> vernacular follows ASD-STE100 Issue 9. It checks the rules that a program
> can check (see [Rules](#rules)), and the rules about grammar guess, so they
> report warnings.

## Usage

```bash
vernacular [options] [file ...]
```

It reads stdin if no files are given, or for a file named `-`. It reads plain
text, Markdown and HTML. Each problem is printed on its own line, at its place
in the file:

```
$ vernacular install.txt
install.txt:14:1: STE 5.1: procedural sentence has 23 words (max 20)
1 problem
```

Options:

- `--mode auto|procedure|description`: the kind of text, which changes some
  rules. With `auto` (the default), each paragraph is a procedure if at least
  half of its sentences and list items are instructions, and a description if
  not. A note (`NOTE:`) is always a description.
- `--dictionary FILE`: also use the words in a dictionary file (see
  [Dictionaries](#dictionaries)). Can be given more than once.
- `--root DIR`: the folder that the `files:` patterns of `--dictionary` are
  from (see [Files](#files)). The default is the current folder.
- `--strict`: also report words that aren't in a dictionary (rule 1.1). Needs a
  dictionary with approved words.
- `--disable RULE[,RULE...]`: don't check these rules, such as `6.6` or `GR-6`.
- `--input text|markdown|html|rst|asciidoc|code|notebook`: the format of the
  input (see
  [Formats](#formats)). By default, it's from the file's extension, and `text`
  for stdin.
- `--output text|json`: the format of the report (see [JSON](#json)). The
  default is `text`.
- `--config FILE`: use the settings in `FILE`, instead of the nearest
  `.vernacular.toml`.
- `--no-config`: don't use a `.vernacular.toml`.

Some rules guess, so they report warnings, which a person must check:

```
$ vernacular install.txt
install.txt:3:20: STE 3.6 (warning): "is held" is the passive voice (make the agent after "by" the subject)
1 problem (1 warning)
```

The exit status is `0` if there are no problems or only warnings, `1` if there
are other problems, and `2` for errors (such as an unknown option), which are
written to stderr. To stop a rule's warnings, use `--disable`.

The standard itself is free from ASD:
[ASD-STE100 Issue 9](https://www.asd-ste100.org/assets/files/ASD-STE100_ISSUE9.pdf).
It isn't included in this repository, since ASD keeps the copyright.

### Formats

The parser is chosen from the file's extension, ignoring case, or with
`--input`:

| Extension | Parser |
|---|---|
| `.adoc` | `asciidoc` |
| `.asc` | `asciidoc` |
| `.asciidoc` | `asciidoc` |
| `.bash` | `code` |
| `.c` | `code` |
| `.cc` | `code` |
| `.cmake` | `code` |
| `.cpp` | `code` |
| `.cr` | `code` |
| `.cs` | `code` |
| `.cxx` | `code` |
| `.dart` | `code` |
| `.elm` | `code` |
| `.ex` | `code` |
| `.exs` | `code` |
| `.fish` | `code` |
| `.go` | `code` |
| `.h` | `code` |
| `.hpp` | `code` |
| `.hs` | `code` |
| `.htm` | `html` |
| `.html` | `html` |
| `.ipynb` | `notebook` |
| `.java` | `code` |
| `.jl` | `code` |
| `.js` | `code` |
| `.jsx` | `code` |
| `.ksh` | `code` |
| `.kt` | `code` |
| `.kts` | `code` |
| `.lua` | `code` |
| `.markdown` | `markdown` |
| `.md` | `markdown` |
| `.mdown` | `markdown` |
| `.mjs` | `code` |
| `.mk` | `code` |
| `.mkd` | `markdown` |
| `.nim` | `code` |
| `.pl` | `code` |
| `.pm` | `code` |
| `.py` | `code` |
| `.pyi` | `code` |
| `.pyw` | `code` |
| `.r` | `code` |
| `.rake` | `code` |
| `.rb` | `code` |
| `.rest` | `rst` |
| `.rs` | `code` |
| `.rst` | `rst` |
| `.scala` | `code` |
| `.sh` | `code` |
| `.sql` | `code` |
| `.swift` | `code` |
| `.toml` | `code` |
| `.ts` | `code` |
| `.tsx` | `code` |
| `.txt` | `text` |
| `.v` | `code` |
| `.vsh` | `code` |
| `.xhtml` | `html` |
| `.yaml` | `code` |
| `.yml` | `code` |
| `.zig` | `code` |
| `.zsh` | `code` |
| `Makefile`, `GNUmakefile`, `Dockerfile`, `Containerfile` | `code` |
| Any other extension | `text` |
| No extension | `text` |
| stdin | `text` |

- **Plain text** (`text`): paragraphs are separated by blank lines. A line
  that starts with a list marker (`-`, `1.`, `a)`, `A.`, `(1)`) is an item of
  a vertical list.
- **Markdown** (`markdown`): headings, table cells and block quotes are
  paragraphs of their own, and list items are items of a vertical list. Code
  blocks, front matter, HTML comments, images and URLs aren't checked. Inline
  code (`` `ON` ``) is quoted text, like a label. Links are their text.
- **reStructuredText** (`rst`): section titles and the cells of tables (grid,
  simple and `list-table`) are paragraphs of their own, and bullet and
  enumerated lists are vertical lists. Literal blocks (after `::`), code and
  navigation directives (such as `code-block`, `literalinclude`, `toctree`
  and `contents`), comments and targets aren't checked. The `note`, `warning`,
  `caution` and `danger` admonitions start with `NOTE:`, `WARNING:`, ..., so
  that the rules for notes and safety instructions check them. Other
  directives (such as Sphinx's `function`) have a signature, which isn't
  checked, and a description, which is. Inline literals (``` ``x`` ```) and roles
  for code (`` :func:`x` ``) are quoted text, and `` :ref:`Title <label>` ``
  and `` `text <url>`_ `` are their text.
- **AsciiDoc** (`asciidoc`): section titles (`== Title`), block titles
  (`.Title`) and table cells (`|===`) are paragraphs of their own, and lists
  (`*`, `-`, `.`, `1.`, checklists and `term:: text`) are vertical lists, with
  `+` continuing an item. Listing, literal, passthrough and comment blocks
  (`----`, `....`, `++++`, `////`), blocks with a style such as `[source]`,
  literal (indented) paragraphs, comments, attribute entries, block macros
  (`image::`, `include::`) and the document header aren't checked.
  Admonitions (`NOTE: ...`, or `[NOTE]` and a block) start with `NOTE:`,
  `WARNING:`, ..., for the rules about notes and safety instructions.
  Monospace (`` `x` ``, `+x+`), attribute references (`{name}`) and `kbd:[]`,
  `btn:[]` and `menu:[]` are quoted text, and links and cross references are
  their text.
- **Code** (`code`): only the comments in source code are checked. Each
  language has its comment syntax, from the file's extension (`--input code`
  is `//`):
  - `//` and `/* */`: V, C, C++, C#, Dart, Go, Java, JavaScript, TypeScript,
    Kotlin, Rust, Scala, Swift and Zig.
  - `#`: Python, shell, Ruby, Perl, YAML, TOML, R, CMake, Elixir, Crystal,
    Julia, Nim, Makefiles and Dockerfiles. In all but Python, `#` starts a
    comment only at the start of a line or after a space (`$#` isn't one).
  - `--` and `/* */`: SQL (`''` in a string is a quote). `--` and `--[[ ]]`:
    Lua. `--` and `{- -}`: Haskell and Elm.

  Line comments on lines after each other are one comment, and a line with only
  the comment marker separates paragraphs. A comment after code on its line is
  a comment of its own. Comment markers in strings don't start comments, and an
  apostrophe in a word (`don't`) isn't a quote. A first line that starts with
  `#!` isn't checked, nor is a comment with no space after its marker that looks
  like code (`#x = f(y)`, `//foo();`).

  In Python, a docstring (a string in triple quotes that starts a statement) is
  checked like a comment. In it, indented lines are text, `name: what it is`
  is a list item (as in `Args:`), and doctests (`>>>` to a blank line) and
  literal blocks (after `::`) aren't checked. In comments:
  - Lines indented by two or more spaces after a blank line, or after a line
    that ends with `:`, are an example (such as code or a table), which isn't
    checked. Indented lines after a list item (`- ...`) continue the item.
  - A line with `::=` (a grammar rule), and its indented lines, isn't checked.
  - A line that starts with a citation of a standard (`ISO/IEC 9075-2:2023,
    17.5, ...`, `RFC 3986`) isn't checked, since it's the title of a part of
    another document. Text after its `: ` is checked.
  - `` `code` `` and `<names>` (as in a grammar or HTML) are quoted text, and
    URLs are removed.
  - A comment that starts with the name of what it documents, as in Go, V and
    Rust (`// close closes the file.` before `fn close()`), has that name as
    quoted text. So `close` isn't read as an instruction ("Close the file"),
    and `recording` isn't an "-ing" form of a verb. The name is one that the
    line after the comment declares (after any attributes, such as `@[heap]`
    or `#[derive(Debug)]`), and it can come after `A`, `An` or `The`. This
    works for functions, methods, types, fields, constants and enum values in
    each language that has `code` comments. A comment before a call
    (`// Close the file.` before `close(f)`), or that uses the name as a verb
    (`// close the file first.`), is still an instruction.
- **Jupyter notebooks** (`notebook`): Markdown cells are read as Markdown, and
  code cells as code (only their comments and docstrings are checked), in the
  notebook's language from its metadata (Python by default). Raw cells and
  outputs aren't checked. Each problem is at its line and column in the
  `.ipynb` file, inside the JSON string.
- **HTML** (`html`): block elements (such as `<p>`, `<h1>`, `<td>` and
  `<div>`) are paragraphs of their own, and `<li>` is an item of a vertical
  list. `<head>`, `<script>`, `<style>`, `<pre>` and comments aren't checked.
  `<code>` is quoted text.

In Markdown, HTML, reStructuredText and AsciiDoc, a list after a paragraph
that ends with `:` ("Do these steps:") belongs to it, as in plain text.

### JSON

`--output json` prints every file that was checked, and its problems, for
tools:

```json
{
  "files": [
    {
      "path": "install.txt",
      "problems": [
        {
          "line": 14,
          "column": 1,
          "rule": "5.1",
          "severity": "error",
          "message": "procedural sentence has 23 words (max 20)"
        }
      ]
    }
  ],
  "problems": 1,
  "warnings": 0
}
```

`severity` is `error` or `warning`. Columns count characters, not bytes. The
exit status is the same as for text.

## Rules

Each rule is named after its number in the standard.

| Rule | Checks |
|---|---|
| 1.1 | Words that vernacular's dictionary knows are not approved, with approved alternatives (`"utilize" is not approved (use "use")`). |
| 1.14 | American English spelling (`colour`, `centre`, `standardise`). |
| 2.1 | Multi-word nouns of more than three words (`the engine transmission housing attachment bolts`). Warning. |
| 3.2 | Progressive tenses (`is adjusting`, `was turning`). Warning. |
| 3.4 | Perfect tenses (`has adjusted`), and the passive voice with another auxiliary verb (`can be adjusted`, `is to be installed`). Warning. |
| 3.5 | The `-ing` form of a verb, other than in a technical noun (`before installing`). Warning. |
| 3.6 | The passive voice with an agent (`is held by the side stay`). Without `by`, it's usually a condition (rule 3.3), such as `the valve is closed`. Warning. |
| 4.2 | No contractions ("don't", "it's"). Leaving out words, the rest of the rule, isn't checked. |
| 4.5 | `the` before a noun with an identifier (`the circuit breaker 36L7`). Missing articles aren't checked, since they can't be told apart from general statements. Warning. |
| 5.1 | At most 20 words in a sentence of a procedure. |
| 5.2 | One instruction in each sentence of a procedure (`Set the switch to ON and release the TEST switch`). Two actions at the same time can't be told apart, so it's a warning. |
| 5.3 | Instructions in the imperative form, not `you must disconnect`. `must` in a safety instruction (`WARNING:`) or a condition (`If you must cut the wire`) isn't reported. Warning. |
| 5.4 | A condition goes first in an instruction, with a comma after it. Reports `Set the switch to NORMAL when the light comes on` (a condition with `if` or `when` after the instruction), and `When the light comes on set the switch` (no comma). Warning. |
| 5.5 | Notes give information, not instructions or requirements (`NOTE: Make sure ...`, `must`). Warning. |
| 6.3 | At most 25 words in a sentence of a description or a note. |
| 6.6 | At most six sentences in a paragraph of a description. |
| 7.2 | A safety instruction (`WARNING:`, `CAUTION:` or `DANGER:`) starts with a command or a condition, not a description (`WARNING: SOLVENTS ARE POISONOUS. ...`). Warning. |
| 7.3 | A safety instruction gives the risk or the possible result (`... CAN CAUSE INJURY`), in a second sentence or with words such as `cause`, `damage` and `because`. Warning. |
| 8.1 | No semicolons. |
| 9.3 | Phrasal verbs, from vernacular's list (`put out` is `extinguish`). Warning. |
| GR-1 | `that` after `make sure` (`Make sure the valve is open`), and, as a warning, after `recommend` and `show` (`The gauge shows the reservoir is full`). |
| GR-6 | No Latin abbreviations (`e.g.`, `i.e.`, `etc.`). |
| GR-7 | Gender-specific pronouns (`he`, `she`, `his`, `her`, ...), and, as a warning, `man` and `woman`, which STE permits only when they're necessary. Names (`Isle of Man`) and strings (`'he'`) aren't reported. |

Quoted text isn't checked for words or grammar, since it's usually a label or
text on a screen that can't be changed. It still counts as one word in a
sentence.

The warnings come from rules about grammar. vernacular doesn't parse
sentences: it guesses the part of speech of each word from a list of function
words (such as "the", "by" and "is"), the dictionaries, a list of common verbs
in procedures (such as "remove" and "install"), and the word's ending (`-ly`,
`-ing`, `-ed`). So it can be wrong, such as when a past participle is
an adjective. A dictionary that gives a word's part of speech (`damaged | adj`)
makes the guesses better. A phrase that a dictionary has as a noun
(`grouping error | tn`) is one noun: its words aren't reported as `-ing` forms
(rule 3.5), and it's one word in a multi-word noun (rule 2.1).

### Dictionaries

STE permits only the words in its dictionary, and technical nouns and
technical verbs (such as part names, and verbs like "ream"). The dictionary of
ASD-STE100 can't be copied, so vernacular has its own lists in `dictionary/`:

- `not_approved.txt` has words that are not approved, with approved
  alternatives. They're common words that have a simpler alternative, such as
  "utilize", "ensure" and "prior to".
- `spelling.txt` has British English spellings and their American English
  spellings.
- `phrasal_verbs.txt` has phrasal verbs made of approved words, with
  alternatives (rule 9.3).

A project can add its own dictionaries with `--dictionary` or in
`.vernacular.toml`. Each line has the forms of a word (or phrase) and its part
of speech, separated by `|`. The columns after them have names, and can be in
any order:

- `instead:` has the approved alternatives of a word that's not approved: one
  for every form, or one for each form.
- `files:` has the files that the word is for (see [Files](#files)). Without
  it, the word is for every file.

```
# Approved words.
remove, removes, removed | v
make sure, makes sure, made sure | v

# Technical nouns (tn) and technical verbs (tv).
reamer, reamers | tn
ream, reams, reamed | tv

# Words that are not approved, with an alternative for each form.
leverage, leverages, leveraged | v | instead: use, uses, used

# A name that is only in some files.
null value eliminated in set function | tn | files: /src/errors.v docs/errors/
```

The parts of speech are `n`, `v`, `adj`, `adv`, `prep`, `conj`, `pron`, `art`,
`tn` and `tv`. A word in a later dictionary replaces the same word in an
earlier one, so a project can approve a word that vernacular's list doesn't.

#### Files

The patterns of `files:` are separated by spaces or commas, and work like the
patterns of a `.gitignore` file (a `\` keeps a space or comma in a pattern).
They're paths from the folder of the `.vernacular.toml` that has the
dictionary, or from `--root` (the current folder by default) for
`--dictionary`:

| Pattern | Matches |
| --- | --- |
| `errors.v` | A file (or folder) with that name, in any folder. |
| `/src/errors.v` | A path from the base folder. A `/` at the start or in the middle (`src/errors.v`) makes the pattern a path. |
| `docs/` | Every file in a folder with that name, in any folder. |
| `*.md` | `*` is any characters except `/`, `?` is one character, and `[a-z]` is one of the characters (`[!a-z]` is any other character). |
| `docs/**/*.md` | `**` is any number of folders. |

A pattern can't start with `!`, or have `.` or `..` in it. A word with
`files:` is never for stdin, which has no path. Like other words, a word with
`files:` replaces the same word in an earlier line or dictionary, but only in
its files.

Words that aren't in any dictionary are only reported with `--strict`, since
they can be technical nouns or technical verbs. Even then, numbers, units,
words in uppercase (`NASA`) and capitalized words that don't start a sentence
(names) aren't reported. `--strict` needs a dictionary with approved words,
such as one that you have permission to make from ASD-STE100.

### Configuration

A `.vernacular.toml` file has settings for the documents in its folder, and
the folders inside it:

```toml
mode = "description"
strict = true
disable = ["6.6", "GR-6"]
dictionaries = ["glossary.txt"]
```

vernacular uses the `.vernacular.toml` in each file's folder, or the nearest
folder above it (for stdin, above the current folder). Paths in it are
relative to its folder. Options on the command line are used with it:
`--mode` replaces `mode`, and the others add to it.

## Development

```bash
v . && ./vernacular test
```

`vernacular test` runs every test in `tests/`, or only the files and
directories given, and prints the results in
[TAP](https://testanything.org) version 13. A failed test has a YAML block with
why it failed, and the expected and actual output:

```
TAP version 13
1..2
not ok 1 - tests/std_5_1_sentence_length/too-long.txt
  ---
  message: 'output differs'
  expected: |
    <stdin>:1:1: STE 5.1: procedural sentence has 20 words (max 20)
    1 problem
  actual: |
    <stdin>:1:1: STE 5.1: procedural sentence has 21 words (max 20)
    1 problem
  ...
ok 2 - rule 5.1 has tests in tests/std_5_1_*/
```

To read it in a terminal, pipe it to a TAP reporter, such as
`./vernacular test | prove -e cat /dev/stdin`, or any reporter from npm.

`vernacular test --update` rewrites the expected output of each test from what
vernacular actually prints.

Each test is a text file with the input, a `--- expected ---` line, and the
exact output (stdout, then stderr):

```
# args: --mode description
The pump moves the fuel from the tank to the engine through two filters.
--- expected ---
```

- `# args:` lines at the top are passed to vernacular, after `--no-config`, so
  that a `.vernacular.toml` above the tests doesn't change them. Files that
  tests use (such as dictionaries) have extensions other than `.txt`, or are
  in a `files/` directory, such as `tests/impl_cli/files/`.
- A `# exit:` line at the top gives the exit status. Without one, it must be `0`
  when the expected output is empty or only has warnings, and not `0`
  otherwise.
- Like [vsql](https://github.com/elliotchance/vsql), files and test
  directories for a rule of the standard start with `std_` and its number, such
  as `rules/std_5_1_sentence_length.v` and `tests/std_5_1_sentence_length/`.
  Every rule must have a test directory. Tests of vernacular itself start with
  `impl_`: `tests/impl_cli/` (options and output), `tests/impl_parser/` and
  `tests/impl_tagger/`.
- `--dump` (used by `tests/impl_parser/` and the word count tests) prints how
  the input was split into paragraphs, sentences, list items, text in
  parentheses and tokens, and the word count of each. `--tags` (used by
  `tests/impl_tagger/`) prints the part of speech that the tagger guessed for
  each word.

## License

MIT. Simplified Technical English and ASD-STE100 are trademarks of ASD,
Brussels. vernacular is not affiliated with ASD.
