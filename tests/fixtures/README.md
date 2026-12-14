# Test fixtures

Every fixture here is synthetic: written for the tests, never copied from a
real transcript.

## claude-code-tasks.jsonl

A Claude Code session transcript with the shape design-doc §8.1 describes,
checked against Claude Code 2.1.336. One session; its todos and what
`harvest` makes of them:

| Todo | Calls | Unfinished? |
|---|---|---|
| #1 Add retry loop | created, completed | no |
| #2 Write a test for retries | created without `toolUseResult` (id from the result text), recorded twice; its update to completed failed | yes, `pending` |
| #3 Update the changelog | created, deleted | no |
| Document the retry setting | create failed | no todo at all |
| #4 Benchmark the retry loop | created, then in progress with a new subject, "Benchmark the retry loop under load" | yes, `in_progress` |

So `harvest` files two tasks, with origins
`claude-code:toolu_fixture_create_2` and `claude-code:toolu_fixture_create_5`.
The file also holds a record of another kind, and its last line is cut
short, as a transcript being written can be.
