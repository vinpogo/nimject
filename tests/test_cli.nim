import std/[strutils, unittest]
import results
import cli
import effects

const
  Loud = OptionSpec(long: "loud", short: 'l', help: "say more")
  Greet = initCommand(
    name = "greet",
    summary = "Greet someone.",
    options = @[OptionSpec(long: "polite", help: "be polite")],
    arguments = @[ArgumentSpec(name: "name", help: "who")],
    handler = proc(
        call: tuple[name: string, polite: bool], effects: var Effects
    ): Result[int, string] =
      effects.add(say((if call.polite: "Dear " else: "Hi ") & call.name))
      ok(0),
  )
  Program = initCli(
    name = "prog",
    version = "1.0",
    header = "prog - a test",
    footer = "The end.",
    commands = @[Greet],
    flags = @[Loud],
  )

proc ran(args: seq[string]): Invocation =
  let invocation = Program.parse(args).get
  check invocation.kind == ikRun
  invocation

suite "flags every command takes":
  test "after the command, before it, or as a short flag":
    check ran(@["greet", "ann", "--loud"]).given("loud")
    check ran(@["--loud", "greet", "ann"]).given("loud")
    check ran(@["greet", "-l", "ann"]).given("loud")
    check not ran(@["greet", "ann"]).given("loud")

  test "the handler reads its own options and arguments, never the flags":
    var effects: Effects
    check ran(@["greet", "--loud", "--polite", "ann"]).handle(effects).get == 0
    check effects == @[say("Dear ann")]

  test "listed in the overview and in each command's help":
    let overview = Program.parse(@["help"]).get.text
    check "Options for every command:\n  -l, --loud  say more" in overview
    let help = Program.parse(@["greet", "--help"]).get.text
    check "--polite" in help and "--loud" in help

  test "an unknown option is still refused":
    check Program.parse(@["greet", "ann", "--quiet"]).error ==
      "unknown option '--quiet' for `prog greet`"
    check Program.parse(@["--loud"]).error.startsWith("no command given")

  test "a command declaring a flag again does not build":
    expect AssertionDefect:
      discard initCli(
        name = "bad",
        version = "1",
        header = "",
        footer = "",
        commands = @[Greet],
        flags = @[OptionSpec(long: "polite", help: "clash")],
      )

suite "the end of options":
  test "every word after -- is an argument":
    var effects: Effects
    check ran(@["greet", "--", "-v"]).handle(effects).get == 0
    check ran(@["greet", "--polite", "--", "--loud"]).handle(effects).get == 0
    check effects == @[say("Hi -v"), say("Dear --loud")]

  test "a flag after -- is not taken":
    check not ran(@["greet", "--", "--loud"]).given("loud")
    check ran(@["greet", "--loud", "--", "-l"]).given("loud")

  test "-- itself is no argument":
    check Program.parse(@["greet", "--"]).error ==
      "`prog greet` expects 1 argument, got 0. See `prog greet --help`."
    check Program.parse(@["greet", "--", "ann", "--"]).error ==
      "`prog greet` expects 1 argument, got 2. See `prog greet --help`."
