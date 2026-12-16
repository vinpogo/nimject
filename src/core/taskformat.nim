## Task files as text (design-doc §5.2 to §5.4): YAML frontmatter read
## leniently, written in canonical form. Pure: no I/O.

import std/[options, sequtils, strutils, sugar, tables]
import results
import yaml, yaml/dom
import ./ids
import ./task

const
  Delimiter = "---"
  Keys = [
    "id", "title", "status", "created", "updated", "source", "origin", "related",
    "done_when", "evidence",
  ]
  OptionalKeys = ["origin", "related", "done_when", "evidence"]
  DraftKeys = ["title", "source", "origin", "related", "done_when"]
  EvidenceKeys = ["commit", "reason"]
  NullScalars = ["", "~", "null", "Null", "NULL"]

func withoutCr(line: string): string =
  if line.endsWith('\r'):
    line[0 ..^ 2]
  else:
    line

func splitFrontmatter*(raw: string): Result[tuple[yaml, body: string], string] =
  ## The YAML between the opening and closing `---` lines, and everything after
  ## the closing one.
  var lineStart = 0
  var yamlStart = -1
  while lineStart <= raw.len:
    let maybeEnd = raw.find('\n', lineStart)
    let lineEnd = if maybeEnd < 0: raw.len else: maybeEnd
    let next =
      if maybeEnd < 0:
        raw.len + 1
      else:
        maybeEnd + 1
    let isDelimiter = raw[lineStart ..< lineEnd].withoutCr == Delimiter
    if yamlStart < 0:
      if not isDelimiter:
        return err("does not begin with a `---` line")
      yamlStart = next
    elif isDelimiter:
      return ok((raw[yamlStart ..< lineStart], raw[min(next, raw.len) ..^ 1]))
    lineStart = next
  err("has no closing `---` line")

func isNull(node: YamlNode): bool =
  node.kind == yScalar and node.tag == yTagQuestionMark and node.content in NullScalars

func isEmpty(node: YamlNode): bool =
  case node.kind
  of yScalar:
    node.isNull or node.content.len == 0
  of ySequence:
    node.elems.len == 0
  of yMapping:
    false

func describe(node: YamlNode): string =
  case node.kind
  of yScalar:
    "'" & node.content & "'"
  of ySequence:
    "a list"
  of yMapping:
    "a mapping"

proc stringIn(node: YamlNode, key: string): Result[string, string] =
  if node.kind != yScalar:
    return err(key & ": must be text, not " & describe(node))
  ok(node.content)

func checkedLine*(text, key: string): Result[string, string] =
  ## `text` without surrounding whitespace, when that is a single line that is
  ## not empty.
  let line = text.strip
  if line.len == 0:
    return err(key & ": must not be empty")
  if line.anyIt(it in {'\n', '\r'}):
    return err(key & ": must be a single line")
  ok(line)

proc lineIn(node: YamlNode, key: string): Result[string, string] =
  checkedLine(?stringIn(node, key), key)

proc enumIn[E: enum](node: YamlNode, key: string, _: typedesc[E]): Result[E, string] =
  let text = ?stringIn(node, key)
  for value in E:
    if $value == text:
      return ok(value)
  err(
    key & ": must be one of " & toSeq(E).mapIt($it).join(", ") & ", not '" & text & "'"
  )

proc timestampIn(node: YamlNode, key: string): Result[string, string] =
  let text = ?stringIn(node, key)
  if not isTimestamp(text):
    return
      err(key & ": must be a UTC time like 2026-12-14T13:02:11Z, not '" & text & "'")
  ok(text)

proc linesIn(node: YamlNode, key: string): Result[seq[string], string] =
  if node.isNull:
    return ok(newSeq[string]())
  if node.kind != ySequence:
    return err(key & ": must be a list, not " & describe(node))
  var lines: seq[string]
  for i, item in node.elems:
    lines.add(?lineIn(item, key & "[" & $i & "]"))
  ok(lines)

proc fieldsOf(
    node: YamlNode, known: openArray[string], where: string
): Result[Table[string, YamlNode], string] =
  var fields: Table[string, YamlNode]
  for key, value in node.fields.pairs:
    if key.kind != yScalar:
      return err(where & "keys must be text")
    if key.content notin known:
      return err(where & "unknown key '" & key.content & "'")
    fields[key.content] = value
  ok(fields)

proc evidenceIn(node: YamlNode, key: string): Result[seq[Evidence], string] =
  if node.isNull:
    return ok(newSeq[Evidence]())
  if node.kind != ySequence:
    return err(key & ": must be a list, not " & describe(node))
  var evidence: seq[Evidence]
  for i, item in node.elems:
    let where = key & "[" & $i & "]"
    if item.kind != yMapping:
      return err(where & ": must be a mapping of commit and reason")
    let fields = ?fieldsOf(item, EvidenceKeys, where & ": ")
    for required in EvidenceKeys:
      if required notin fields:
        return err(where & ": missing " & required)
    evidence.add(
      Evidence(
        commit: ?lineIn(fields["commit"], where & ".commit"),
        reason: ?lineIn(fields["reason"], where & ".reason"),
      )
    )
  ok(evidence)

proc frontmatterOf(
    raw: string, known, required: openArray[string]
): Result[tuple[fields: Table[string, YamlNode], body: string], string] =
  ## The frontmatter's keys, those with an empty value left out, and the body.
  let (yamlSource, body) = ?splitFrontmatter(raw)
  if yamlSource.strip.len == 0:
    return err("frontmatter is empty")
  let root = ?catch(loadAs[YamlNode](yamlSource)).mapErr(
    e => "frontmatter is not valid YAML: " & e.msg
  )
  if root.kind != yMapping:
    return err("frontmatter must be a mapping, not " & describe(root))
  var fields = ?fieldsOf(root, known, "")
  for key in OptionalKeys:
    if key in fields and fields[key].isEmpty:
      fields.del(key)
  for key in required:
    if key notin fields or fields[key].isNull:
      return err(key & ": missing")
  ok((fields, body))

proc parseTask*(raw: string): Result[Task, string] =
  let (fields, body) = ?frontmatterOf(raw, Keys, Keys[0 .. 5])
  let id = ?lineIn(fields["id"], "id")
  if not isValidId(id):
    return err(
      "id: must be " & $IdLength & " characters of " & IdAlphabet & ", not '" & id & "'"
    )
  var task = Task(
    id: id,
    title: ?lineIn(fields["title"], "title"),
    status: ?enumIn(fields["status"], "status", Status),
    created: ?timestampIn(fields["created"], "created"),
    updated: ?timestampIn(fields["updated"], "updated"),
    source: ?enumIn(fields["source"], "source", Source),
    body: body,
  )
  if "origin" in fields:
    task.origin = some(?lineIn(fields["origin"], "origin"))
  if "related" in fields:
    task.related = ?linesIn(fields["related"], "related")
  if "done_when" in fields:
    task.doneWhen = ?linesIn(fields["done_when"], "done_when")
  if "evidence" in fields:
    task.evidence = ?evidenceIn(fields["evidence"], "evidence")
  if task.status == stSuspected and task.evidence.len == 0:
    return err("evidence: a suspected task needs at least one")
  ok(task)

proc parseDraft*(raw: string): Result[Draft, string] =
  ## A task as `add -` reads it: frontmatter with a title and any of source,
  ## origin, related and done_when, then the body. Source is `manual` unless
  ## it says otherwise.
  let (fields, body) = ?frontmatterOf(raw, DraftKeys, ["title"])
  var draft =
    Draft(title: ?lineIn(fields["title"], "title"), source: srcManual, body: body)
  if "source" in fields and not fields["source"].isNull:
    draft.source = ?enumIn(fields["source"], "source", Source)
  if "origin" in fields:
    draft.origin = some(?lineIn(fields["origin"], "origin"))
  if "related" in fields:
    draft.related = ?linesIn(fields["related"], "related")
    for entry in draft.related:
      if leavesRepository(entry):
        return err(notFromRoot(entry))
  if "done_when" in fields:
    draft.doneWhen = ?linesIn(fields["done_when"], "done_when")
  ok(draft)

func skipDigits(s: string, i: var int, least, most: int): bool =
  var count = 0
  while i < s.len and s[i] in Digits and count < most:
    inc i
    inc count
  count >= least

func skipChar(s: string, i: var int, chars: set[char]): bool =
  result = i < s.len and s[i] in chars
  if result:
    inc i

func skipBlanks(s: string, i: var int): bool =
  ## Whether there were any.
  let start = i
  while i < s.len and s[i] in {' ', '\t'}:
    inc i
  i > start

func isYaml11Timestamp(s: string): bool =
  ## A YAML 1.1 timestamp: `2026-12-14`, `2026-12-14T13:02:11Z`,
  ## `2026-12-14 13:02:11.5 +01:00` and the like.
  var i = 0
  if not (
    s.skipDigits(i, 4, 4) and s.skipChar(i, {'-'}) and s.skipDigits(i, 1, 2) and
    s.skipChar(i, {'-'}) and s.skipDigits(i, 1, 2)
  ):
    return false
  if i == s.len:
    return true
  if not (s.skipChar(i, {'T', 't'}) or s.skipBlanks(i)):
    return false
  if not (
    s.skipDigits(i, 1, 2) and s.skipChar(i, {':'}) and s.skipDigits(i, 2, 2) and
    s.skipChar(i, {':'}) and s.skipDigits(i, 2, 2)
  ):
    return false
  if s.skipChar(i, {'.'}):
    discard s.skipDigits(i, 0, s.len)
  discard s.skipBlanks(i)
  if s.skipChar(i, {'Z'}):
    return i == s.len
  if s.skipChar(i, {'+', '-'}):
    if not s.skipDigits(i, 1, 2):
      return false
    if s.skipChar(i, {':'}) and not s.skipDigits(i, 2, 2):
      return false
  i == s.len

func isSexagesimal(s: string): bool =
  ## A YAML 1.1 base-60 number, unsigned: `1:20`, `190:20:30.15`.
  let parts = s.split(':')
  if parts.len < 2 or parts[0].len == 0 or parts[0][0] notin Digits or
      not parts[0].allIt(it in Digits + {'_'}):
    return false
  let (last, fraction) =
    if '.' in parts[^1]:
      let at = parts[^1].find('.')
      (parts[^1][0 ..< at], parts[^1][at + 1 .. ^1])
    else:
      (parts[^1], "")
  for part in parts[1 ..^ 2] & last:
    if part.len notin 1 .. 2 or not part.allIt(it in Digits) or
        (part.len == 2 and part[0] notin {'0' .. '5'}):
      return false
  fraction.allIt(it in Digits + {'_'})

func isRadixInt(s, prefix: string, digits: set[char]): bool =
  s.len > prefix.len and s.startsWith(prefix) and
    s[prefix.len .. ^1].allIt(it in digits + {'_'})

func readsAsOtherThanText(s: string): bool =
  ## Whether a YAML 1.2 or 1.1 reader would take `s`, written plain, for a
  ## null, a boolean, a number, a date or a special key.
  let lowered = s.toLowerAscii
  let unsigned =
    if lowered.len > 0 and lowered[0] in {'+', '-'}:
      lowered[1 .. ^1]
    else:
      lowered
  lowered in
    ["null", "~", "true", "false", "yes", "no", "on", "off", "y", "n", "=", "<<"] or
    unsigned in [".inf", ".nan"] or catch(parseFloat(s)).isOk or catch(parseInt(s)).isOk or
    unsigned.isRadixInt("0x", HexDigits) or unsigned.isRadixInt("0o", {'0' .. '7'}) or
    unsigned.isRadixInt("0b", {'0', '1'}) or unsigned.isSexagesimal or
    s.isYaml11Timestamp

func needsQuotes(s: string): bool =
  s.len == 0 or s[0] in Whitespace or s[^1] in Whitespace or
    s[0] in {
      '-', '?', ':', ',', '[', ']', '{', '}', '#', '&', '*', '!', '|', '>', '\'', '"',
      '%', '@', '`',
    } or s.endsWith(':') or ": " in s or " #" in s or s.anyIt(it < ' ' or it == '\x7f') or
    readsAsOtherThanText(s)

func quoted(s: string): string =
  result = "\""
  for c in s:
    case c
    of '"':
      result.add("\\\"")
    of '\\':
      result.add("\\\\")
    of '\n':
      result.add("\\n")
    of '\t':
      result.add("\\t")
    of '\r':
      result.add("\\r")
    elif c < ' ' or c == '\x7f':
      result.add("\\x" & toHex(ord(c), 2))
    else:
      result.add(c)
  result.add("\"")

func scalar(s: string): string =
  if needsQuotes(s):
    quoted(s)
  else:
    s

func renderTask*(task: Task): string =
  ## The canonical form (§5.4). `parseTask(renderTask(t)) == ok(t)` for every
  ## valid task.
  var lines = @[
    Delimiter,
    "id: " & scalar(task.id),
    "title: " & scalar(task.title),
    "status: " & $task.status,
    "created: " & task.created,
    "updated: " & task.updated,
    "source: " & $task.source,
  ]
  if task.origin.isSome:
    lines.add("origin: " & scalar(task.origin.get))
  for (key, items) in [("related", task.related), ("done_when", task.doneWhen)]:
    if items.len > 0:
      lines.add(key & ":")
      for item in items:
        lines.add("  - " & scalar(item))
  if task.evidence.len > 0:
    lines.add("evidence:")
    for e in task.evidence:
      lines.add("  - commit: " & scalar(e.commit))
      lines.add("    reason: " & scalar(e.reason))
  lines.add(Delimiter)
  lines.join("\n") & "\n" & task.body
