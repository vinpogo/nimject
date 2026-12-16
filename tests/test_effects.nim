import std/[os, unittest]
import results
import effects
import support

suite "effects":
  test "say what they would do":
    check describe(say("hi")) == "say: hi"
    check describe(print("as is\n\n")) == "print: as is\n\n"
    check describe(writeTo("/r/a.md", "12345")) == "write /r/a.md (5 bytes)"
    check describe(createDirectory("/r/.tasks")) == "create directory /r/.tasks"
    check describe(deleteAt("/r/a.md")) == "delete /r/a.md"
    check not say("hi").changesFiles
    check not print("hi").changesFiles
    check deleteAt("/r/a.md").changesFiles

  test "are performed in order":
    let dir = freshDir("effects-perform")
    check perform(
      @[
        createDirectory(dir / "sub"),
        writeTo(dir / "sub" / "a.md", "one"),
        writeTo(dir / "sub" / "a.md", "two"),
        writeTo(dir / "sub" / "b.md", "gone"),
        deleteAt(dir / "sub" / "b.md"),
      ]
    ).isOk
    check readFile(dir / "sub" / "a.md") == "two"
    check not fileExists(dir / "sub" / "b.md")

  test "a write leaves no temporary file behind":
    let dir = freshDir("effects-atomic")
    check perform(@[writeTo(dir / "a.md", "x")]).isOk
    var names: seq[string]
    for kind, path in walkDir(dir):
      names.add(extractFilename(path))
    check names == @["a.md"]

  test "stop at the first that fails":
    let dir = freshDir("effects-fail")
    let performed =
      perform(@[writeTo(dir / "missing" / "a.md", "x"), writeTo(dir / "b.md", "never")])
    check performed.isErr
    check not fileExists(dir / "b.md")

suite "a dry run":
  test "describes the changes on stderr, from the base, and keeps what is said":
    let effects = @[
      warn("careful"),
      createDirectory("/r/.tasks"),
      writeTo("/r/.tasks/a.md", "12345"),
      deleteAt("/r/.tasks/b.md"),
      say("a"),
    ]
    check effects.dryRun("/r") ==
      @[
        warn("careful"),
        warn("would create directory .tasks"),
        warn("would write .tasks/a.md (5 bytes)"),
        warn("would delete .tasks/b.md"),
        say("a"),
        warn(DryRunNotice),
      ]

  test "changes nothing when performed":
    let dir = freshDir("effects-dry-run")
    check perform(@[writeTo(dir / "a.md", "x"), deleteAt(dir / "b.md")].dryRun(dir)).isOk
    check not fileExists(dir / "a.md")

  test "of a command that only reads still says so":
    check @[say("listed")].dryRun("/r") == @[say("listed"), warn(DryRunNotice)]
    check @[print("shown")].dryRun("/r") == @[print("shown"), warn(DryRunNotice)]
