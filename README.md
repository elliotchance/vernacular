# vernacular 💬

vernacular checks that text follows
[Simplified Technical English](https://www.asd-ste100.org) (ASD-STE100), the
controlled language for technical documentation.

> [!NOTE]
> vernacular is early work. It checks only a few of the rules so far.

## Usage

```bash
vernacular [options] [file ...]
```

It reads stdin if no files are given, or for a file named `-`. Each problem is
printed on its own line:

```
$ vernacular install.txt
install.txt:14:1: STE 5.1: procedural sentence has 23 words (max 20)
1 problem
```

Options:

- `--mode procedure|description`: the kind of text, which changes some limits
  (default: `procedure`).

The exit status is `0` if there are no problems, `1` if there are, and `2` for
errors.

The standard itself is free from ASD:
[ASD-STE100 Issue 9](https://www.asd-ste100.org/assets/files/ASD-STE100_ISSUE9.pdf).
It isn't included in this repository, since ASD keeps the copyright.

## Rules

Each rule is named after its number in the standard.

| Rule | Checks |
|---|---|
| 1.1 | Words that vernacular's dictionary knows are not approved, with approved alternatives (`"utilize" is not approved (use "use")`). |
| 1.14 | American English spelling (`colour`, `centre`, `standardise`). |
| 4.2 | No contractions ("don't", "it's"). Leaving out words, the rest of the rule, isn't checked. |
| 5.1 | At most 20 words in a sentence of a procedure (the default `--mode`). |
| 6.3 | At most 25 words in a sentence of a description (`--mode description`). |
| 6.6 | At most six sentences in a paragraph of a description (`--mode description`). |
| 8.1 | No semicolons. |
| GR-6 | No Latin abbreviations (`e.g.`, `i.e.`, `etc.`). |

Quoted text isn't checked by 1.1, 1.14, 4.2, 8.1 or GR-6, since it's usually a
label or text on a screen that can't be changed.

### Dictionary

STE permits only the words in its dictionary, and technical nouns and
technical verbs (such as part names, and verbs like "ream"). The dictionary of
ASD-STE100 can't be copied, so vernacular has its own lists in `dictionary/`:

- `not_approved.txt` has words that are not approved, with approved
  alternatives. They're common words that have a simpler alternative, such as
  "utilize", "ensure" and "prior to".
- `spelling.txt` has British English spellings and their American English
  spellings.

Words that aren't in these lists aren't reported, since they can be technical
nouns or technical verbs.

Words are counted for sentence length as rules 8.4 to 8.7 say:

- Each item of a vertical list is a sentence of its own, separate from the
  sentence before the list. A line that starts with `-`, `*`, `•`, `1.`, `a)`
  or `(1)` is an item, and the marker isn't counted.
- Text in parentheses counts as one word, and is also a sentence of its own.
- A number together with its unit of measurement counts as one word (`20 kg`,
  `10 °C`, `10 degrees Celsius`), and so do `No. 1`, abbreviations,
  alphanumeric identifiers (`36L7`) and hyphenated words.
- Quoted text counts as one word, in quotation marks or in uppercase letters
  (`the TEST POWER switch`).
- A run of capitalized words, not at the start of a sentence, counts as one
  word, since it's usually a proper noun, title or heading (`the United States
  of America`, `refer to Fault Isolation`).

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
exact output:

```
# args: --mode description
The pump moves the fuel from the tank to the engine through two filters.
--- expected ---
```

- `# args:` lines at the top are passed to vernacular.
- A `# exit:` line at the top gives the exit status. Without one, it must be `0`
  when the expected output is empty, and not `0` otherwise.
- Like [vsql](https://github.com/elliotchance/vsql), files and test
  directories for a rule of the standard start with `std_` and its number, such
  as `rules/std_5_1_sentence_length.v` and `tests/std_5_1_sentence_length/`.
  Every rule must have a test directory.
- `--dump` (used by `tests/parser/` and the word count tests) prints how the
  input was split into paragraphs, sentences, list items, text in parentheses
  and tokens, and the word count of each.

## License

MIT. Simplified Technical English and ASD-STE100 are trademarks of ASD,
Brussels. vernacular is not affiliated with ASD.
