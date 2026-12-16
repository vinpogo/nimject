import std/[options, strutils, unittest]
import results
import core/ids
import support

suite "ids":
  test "valid ids":
    check isValidId("k7m2q")
    check not isValidId("k7m2")
    check not isValidId("k7m2i")
    check not isValidId("K7M2Q")

  test "each random byte picks a character, modulo the alphabet's 32":
    let id = freshId(@[], fixedBytes(@[@[0'u8, 31, 32, 255, 100]])).get
    check id == "0z0z4"
    check isValidId(id)

  test "a taken id is drawn again":
    let bytes = fixedBytes(@[@[0'u8, 0, 0, 0, 0], @[1'u8, 1, 1, 1, 1]])
    check freshId(@["00000"], bytes).get == "11111"

  test "giving up when every draw is taken":
    check freshId(@["00000"], fixedBytes(@[@[0'u8, 0, 0, 0, 0]])).error ==
      "found no free id in 100 attempts"

suite "file names":
  test "slugs":
    check slugFor("Retry on 429 in sync client!") == "retry-on-429-in-sync-client"
    check slugFor("Ship a Claude Code plugin with skill and hooks") ==
      "ship-a-claude-code-plugin-with-skill-and"
    check slugFor("日本語") == "task"
    check slugFor("") == "task"

  test "a first word too long for a slug is cut to fit":
    let slug = slugFor("Pneumonoultramicroscopicsilicovolcanoconiosis-check is flaky")
    check slug == "pneumonoultramicroscopicsilicovolcanocon"
    check slug.len == MaxSlugLength
    check taskFileName("k7m2q", "x".repeat(41)) == "k7m2q-" & "x".repeat(40) & ".md"
    check idOfFileName(taskFileName("k7m2q", "x".repeat(41))) == some("k7m2q")
    check taskFileName("k7m2q", "Retry, now") == "k7m2q-retry-now.md"

  test "the id a file is named for":
    check idOfFileName("k7m2q-retry-on-429.md") == some("k7m2q")
    check idOfFileName("k7m2q.md").isNone
    check idOfFileName("k7m2q-.md").isNone
    check idOfFileName("k7m2q-Retry.md").isNone
    check idOfFileName("k7m2q-retry.txt").isNone
    check idOfFileName("README.md").isNone

  test "the id a file takes, named like a task or not":
    check idTakenBy("k7m2q-ok.md") == some("k7m2q")
    check idTakenBy("aaaaa.md") == some("aaaaa")
    check idTakenBy("README.md").isNone
    check idTakenBy("abc").isNone
