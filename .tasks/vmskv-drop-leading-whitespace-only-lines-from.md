---
id: vmskv
title: Drop leading whitespace-only lines from a harvested body
status: open
created: 2026-12-15T17:05:16Z
updated: 2026-12-15T17:05:16Z
source: conversation
related:
  - src/core/transcript.nim
done_when:
  - a todo description `"  \nDetails"` is harvested with a body starting at `Details`, keeping the first real line's indentation (design-doc §8.1)
---
## Why
The leading strip removes newlines only, but §8.1 says the body comes
without leading blank lines. A description `"  \nDetails"` becomes a body
whose first line is two spaces. Found in a codebase review.
