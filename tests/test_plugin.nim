## The Claude Code plugin (design-doc §10) against the binary it drives.

import std/[json, os, sets, strutils, unittest]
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

suite "the Claude Code plugin":
  test "the marketplace lists the plugin under its own name":
    let marketplace = parseFile(ProjectRoot / ".claude-plugin" / "marketplace.json")
    let entry = marketplace["plugins"][0]
    let source = ProjectRoot / entry["source"].getStr
    check marketplace["plugins"].len == 1
    check source == PluginDir / "."
    check entry["name"] ==
      parseFile(PluginDir / ".claude-plugin" / "plugin.json")["name"]

  test "hooks run `nimject hook` at session start and end and before compaction":
    check hookEvents() == @["SessionStart", "PreCompact", "SessionEnd"]
    check hookCommands() == toHashSet(["command: nimject hook"])

  test "`nimject hook` takes every event the plugin hands it":
    let repo = freshTaskRepo("plugin-events")
    let transcript = repo / "session.jsonl"
    writeFile(transcript, "")
    for event in hookEvents():
      var effects: Effects
      let stdin =
        $(%*{"hook_event_name": event, "cwd": repo, "transcript_path": transcript})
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
