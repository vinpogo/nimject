import std/[json, options, unittest]
import core/[task, taskjson]

suite "tasks as JSON":
  test "every key, spelled as in the file, with the body":
    let task = Task(
      id: "k7m2q",
      title: "T",
      status: stSuspected,
      created: "2026-12-14T13:02:11Z",
      updated: "2026-12-14T14:00:00Z",
      source: srcHarvest,
      origin: some("o"),
      related: @["src/a.nim"],
      doneWhen: @["d"],
      evidence: @[Evidence(commit: "abc", reason: "r")],
      body: "b\n",
    )
    check task.toJson ==
      %*{
        "id": "k7m2q",
        "title": "T",
        "status": "suspected",
        "created": "2026-12-14T13:02:11Z",
        "updated": "2026-12-14T14:00:00Z",
        "source": "harvest",
        "origin": "o",
        "related": ["src/a.nim"],
        "done_when": ["d"],
        "evidence": [{"commit": "abc", "reason": "r"}],
        "body": "b\n",
      }

  test "absent values are null or empty, never missing":
    let json = Task(id: "k7m2q", title: "T").toJson
    check json["origin"].kind == JNull
    check json["related"] == newJArray()
    check json["evidence"] == newJArray()
