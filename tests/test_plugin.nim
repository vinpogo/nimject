## The Claude Code plugin (design-doc §10) against the binary it drives.

import std/[json, os, osproc, sequtils, sets, strtabs, strutils, unittest]
import results
import effects
import commands/hook
import support

const
  PluginDir = ProjectRoot / "plugin"
  SkillFile = PluginDir / "skills" / "tasks" / "SKILL.md"

proc hookEvents(): seq[string] =
  for event, groups in parseFile(PluginDir / "hooks" / "hooks.json")["hooks"]:
    result.add(event)

proc hookCommands(): HashSet[string] =
  for event, groups in parseFile(PluginDir / "hooks" / "hooks.json")["hooks"]:
    for group in groups:
      for hook in group["hooks"]:
        result.incl(hook["type"].getStr & ": " & hook["command"].getStr)

proc runHook(path, dir, input: string): tuple[stdout, stderr: string, code: int] =
  ## The plugin's hook command run as Claude Code runs it, by `sh -c`, with
  ## `path` first on the PATH and the todo tools on, whatever the caller's
  ## environment says.
  let command = hookCommands().toSeq[0].split(": ", maxsplit = 1)[1]
  var env = newStringTable()
  for key, value in envPairs():
    env[key] = value
  env["PATH"] = path & PathSep & getEnv("PATH")
  env["CLAUDE_CODE_ENABLE_TODO_TOOLS"] = "1"
  let outFile = dir / "hook.stdout"
  let errFile = dir / "hook.stderr"
  let (_, code) = execCmdEx(
    "sh -c " & quoteShell(command) & " >" & quoteShell(outFile) & " 2>" &
      quoteShell(errFile),
    env = env,
    workingDir = dir,
    input = input,
  )
  (readFile(outFile), readFile(errFile), code)

suite "the Claude Code plugin":
  test "the marketplace lists the plugin under its own name":
    let marketplace = parseFile(ProjectRoot / ".claude-plugin" / "marketplace.json")
    let entry = marketplace["plugins"][0]
    let source = ProjectRoot / entry["source"].getStr
    check marketplace["plugins"].len == 1
    check source == PluginDir / "."
    check entry["name"] ==
      parseFile(PluginDir / ".claude-plugin" / "plugin.json")["name"]

  test "the plugin carries the version of the release it comes with":
    let plugin = parseFile(PluginDir / ".claude-plugin" / "plugin.json")
    check plugin["version"] == parseFile(ProjectRoot / "package.json")["version"]

  test "hooks run `nimject hook` at session start and end, before compaction, and after each todo tool call":
    check hookEvents() == @["SessionStart", "PostToolUse", "PreCompact", "SessionEnd"]
    let toolHooks =
      parseFile(PluginDir / "hooks" / "hooks.json")["hooks"]["PostToolUse"]
    check toolHooks.len == 1
    check toolHooks[0]["matcher"].getStr == "TaskCreate|TaskUpdate"
    check hookCommands().len == 1
    check hookCommands().toSeq[0].startsWith("command: nimject hook || ")

  test "the hook command files a todo the agent creates":
    let repo = freshTaskRepo("plugin-hook-todo")
    let input = $(
      %*{
        "session_id": "s1",
        "hook_event_name": "PostToolUse",
        "cwd": repo,
        "tool_name": "TaskCreate",
        "tool_input": {"subject": "Write the retry test"},
        "tool_response": {"task": {"id": "1"}},
        "tool_use_id": "toolu_1",
      }
    )
    let run = runHook(ProjectRoot, repo, input)
    check run.code == 0
    check run.stdout == ""
    check taskFiles(repo).len == 1

  test "the hook command runs `nimject hook`":
    let repo = freshTaskRepo("plugin-hook-command")
    let input = $(%*{"hook_event_name": "SessionStart", "cwd": repo})
    let run = runHook(ProjectRoot, repo, input)
    check run.code == 0
    check run.stdout == "nimject: no tasks in .tasks.\n"
    check run.stderr == ""

  test "the hook command says so when nimject has no `hook`":
    let dir = freshDir("plugin-old-nimject")
    let oldNimject = dir / "nimject"
    writeFile(
      oldNimject,
      "#!/bin/sh\n" & "[ \"$1\" = version ] && echo 0.0.1 && exit 0\n" &
        "echo \"nimject: unknown command '$1'\" >&2\nexit 1\n",
    )
    setFilePermissions(oldNimject, {fpUserRead, fpUserWrite, fpUserExec})
    let run = runHook(dir, dir, "{}")
    check run.code == 1
    check run.stdout == ""
    check "(found: 0.0.1); install the nimject release of the plugin's version" in
      run.stderr

  test "`nimject hook` takes every event the plugin hands it":
    let repo = freshTaskRepo("plugin-events")
    let transcript = repo / "session.jsonl"
    writeFile(transcript, "")
    for event in hookEvents():
      var effects: Effects
      let stdin = $(
        %*{
          "hook_event_name": event,
          "cwd": repo,
          "transcript_path": transcript,
          "session_id": "s1",
          "tool_name": "TaskCreate",
          "tool_input": {"subject": "A"},
          "tool_response": {"task": {"id": "1"}},
          "tool_use_id": "toolu_1",
        }
      )
      checkpoint event
      check cmdHook(testContext(repo, stdin), effects).isOk

  test "the skill has a description":
    let skill = readFile(SkillFile)
    check skill.startsWith("---\ndescription: ")

  test "every command the skill names exists":
    let dir = freshRepo("plugin-skill-commands")
    var named: HashSet[string]
    var inCode = false
    for line in readFile(SkillFile).splitLines:
      if line.startsWith("```"):
        inCode = not inCode
        continue
      let calls =
        if inCode:
          ("`" & line.strip).split("`nimject ")
        else:
          line.split("`nimject ")
      for after in calls[1 ..^ 1]:
        let word = after.split({' ', '`'})[0]
        if word.len > 0 and word.allCharsInSet({'a' .. 'z'}):
          named.incl(word)
    check named.len >= 10
    for command in named:
      checkpoint command
      check nimject(command & " --help", dir).code == 0
