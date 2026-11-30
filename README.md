# vernacular 💬

vernacular checks that text follows
[Simplified Technical English](https://www.asd-ste100.org) (ASD-STE100), the
controlled language for technical documentation.

> [!NOTE]
> vernacular is early work. It only checks sentence length so far.

## Usage

```bash
vernacular [options] [file ...]
```

It reads stdin if no files are given, or for a file named `-`. Each problem is
printed on its own line:

```
$ vernacular install.txt
install.txt:14:1: sentence-too-long: procedural sentence has 23 words (max 20)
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

| Rule | Checks |
|---|---|
| `sentence-too-long` | At most 20 words in a procedural sentence and 25 in a descriptive one. Numbers count as words, punctuation doesn't. |

## Development

```bash
v . && ./vernacular test
```

`vernacular test` runs every test in `tests/`, or only the files and
directories given. `vernacular test --update` rewrites the expected output of
each test from what vernacular actually prints.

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
- Every rule must have a directory in `tests/` named after it.
- `--dump` (used by `tests/parser/`) prints how the input was split into
  paragraphs, sentences and tokens.

## License

MIT. Simplified Technical English and ASD-STE100 are trademarks of ASD,
Brussels. vernacular is not affiliated with ASD.
