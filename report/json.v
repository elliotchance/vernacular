module report

import strings

// json is the problems in every file (including the files without any), for
// tools. Columns count characters, as in the text report:
//
//   {
//     "files": [
//       {
//         "path": "install.txt",
//         "problems": [
//           {
//             "line": 14,
//             "column": 1,
//             "rule": "5.1",
//             "severity": "error",
//             "message": "procedural sentence has 23 words (max 20)"
//           }
//         ]
//       }
//     ],
//     "problems": 1,
//     "warnings": 0
//   }
//
// "severity" is "error" or "warning".
pub fn json(files []File) string {
	mut b := strings.new_builder(1024)
	mut total := 0
	mut warnings := 0
	b.write_string('{\n  "files": [')
	for i, file in files {
		b.write_string(if i == 0 { '\n' } else { ',\n' })
		b.write_string('    {\n      "path": ${json_string(file.path)},\n      "problems": [')
		for j, p in file.problems {
			b.write_string(if j == 0 { '\n' } else { ',\n' })
			b.write_string('        {\n')
			b.write_string('          "line": ${p.line},\n')
			b.write_string('          "column": ${p.col},\n')
			b.write_string('          "rule": ${json_string(p.rule)},\n')
			b.write_string('          "severity": ${json_string(p.severity.str())},\n')
			b.write_string('          "message": ${json_string(p.message)}\n')
			b.write_string('        }')
		}
		if file.problems.len > 0 {
			b.write_string('\n      ')
		}
		b.write_string(']\n    }')
		total += file.problems.len
		warnings += file.problems.filter(it.severity == .warning).len
	}
	if files.len > 0 {
		b.write_string('\n  ')
	}
	b.write_string('],\n  "problems": ${total},\n  "warnings": ${warnings}\n}\n')
	return b.str()
}

// json_string is s as a JSON string, in quotes.
fn json_string(s string) string {
	mut b := strings.new_builder(s.len + 2)
	b.write_u8(`"`)
	for r in s.runes() {
		match r {
			`"` {
				b.write_string('\\"')
			}
			`\\` {
				b.write_string('\\\\')
			}
			`\n` {
				b.write_string('\\n')
			}
			`\r` {
				b.write_string('\\r')
			}
			`\t` {
				b.write_string('\\t')
			}
			else {
				if r < 0x20 {
					b.write_string('\\u${u32(r):04x}')
				} else {
					b.write_string(r.str())
				}
			}
		}
	}
	b.write_u8(`"`)
	return b.str()
}
