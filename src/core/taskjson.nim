## A task as JSON, for every command's `--json` (design-doc §7): its
## frontmatter keys as the file spells them, and its body.

import std/[json, options]
import ./task

func toJson*(task: Task): JsonNode =
  result = %*{
    "id": task.id,
    "title": task.title,
    "status": $task.status,
    "created": task.created,
    "updated": task.updated,
    "source": $task.source,
    "origin": (if task.origin.isSome: %task.origin.get else: newJNull()),
    "related": task.related,
    "done_when": task.doneWhen,
    "evidence": newJArray(),
    "body": task.body,
  }
  for e in task.evidence:
    result["evidence"].add(%*{"commit": e.commit, "reason": e.reason})
