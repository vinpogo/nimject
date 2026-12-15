---
id: e58kj
title: Ignore a whole TaskUpdate whose status nimject does not know
status: open
created: 2026-12-15T17:05:16Z
updated: 2026-12-15T17:05:16Z
source: conversation
related:
  - src/core/transcript.nim
  - tests/test_transcript.nim
done_when:
  - a TaskUpdate with an unrecognised status changes neither status, subject nor description, as design-doc §8.1 says, or §8.1 is reworded to match the code
---
## Why
§8.1 says an update with a status other than the listed ones changes
nothing. The code skips the status but still applies `subject` and
`description`: `{"taskId":"1","status":"blocked","subject":"B"}` renames
the todo, and it is filed as "B". The test only checks the status. Found
in a codebase review.
