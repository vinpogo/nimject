---
id: f605x
title: Parse and write task files
status: open
created: 2026-12-14T17:11:43Z
updated: 2026-12-14T17:11:43Z
source: conversation
related:
  - src/task.nim
  - tests/test_task.nim
done_when:
  - a task file parses into a typed value, with every §5.2 rule checked
  - writing a parsed task gives its canonical form (§5.4) and keeps the body byte for byte
  - parse errors name the file and the key
---
## Why
Every command reads or writes task files; this is the base.

## Sketch
- Frontmatter split and canonical writer as in huglund (`src/core/vault/yaml_doc.nim`, `serializeFragment`), rewritten to return `Result`.
- Read with NimYAML, write by hand.
