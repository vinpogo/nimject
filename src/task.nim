## A task file (design-doc §5): its name, its frontmatter and its body, read
## leniently and written in canonical form.

import std/[options, sequtils, strutils, sugar, tables, times]
import results
import yaml, yaml/dom
import ./sysio

type
  Status* = enum
    stOpen = "open"
    stActive = "active"
    stSuspected = "suspected"

  Source* = enum
    srcManual = "manual"
    srcConversation = "conversation"
    srcHarvest = "harvest"
    srcImport = "import"

  Evidence* = object
    commit*: string
    reason*: string

  Task* = object
    id*: string
    title*: string
    status*: Status
    created*: string
    updated*: string
    source*: Source
    origin*: Option[string]
    related*: seq[string]
    doneWhen*: seq[string]
    evidence*: seq[Evidence]
    body*: string ## Everything after the closing `---` line, byte for byte.

  Draft* = object ## What whoever adds a task says about it (§7, `add`).
    title*: string
    source*: Source
    origin*: Option[string]
    related*: seq[string]
    doneWhen*: seq[string]
    body*: string

const
  IdAlphabet* = "0123456789abcdefghjkmnpqrstvwxyz"
  IdLength* = 5
  MaxSlugLength* = 40
  FallbackSlug = "task"
  Delimiter = "---"
  Keys = [
    "id", "title", "status", "created", "updated", "source", "origin", "related",
    "done_when", "evidence",
  ]
  OptionalKeys = ["origin", "related", "done_when", "evidence"]
  DraftKeys = ["title", "source", "origin", "related", "done_when"]
  EvidenceKeys = ["commit", "reason"]
  TimestampFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
  NullScalars = ["", "~", "null", "Null", "NULL"]

func isValidId*(s: string): bool =
  s.len == IdLength and s.allIt(it in IdAlphabet)

func isValidSlug(s: string): bool =
  s.len in 1 .. MaxSlugLength and
    s.split('-').allIt(it.len > 0 and it.allIt(it in {'a' .. 'z', '0' .. '9'}))

func slugFor*(title: string): string =
  ## The title's ASCII words, lowercased and joined by `-`, as many as fit.
  var words: seq[string]
  var word = ""
  for c in title.toLowerAscii & " ":
    if c in {'a' .. 'z', '0' .. '9'}:
      word.add(c)
    elif word.len > 0:
      words.add(word)
      word = ""
  for w in words:
    let grown =
      if result.len == 0:
        w
      else:
        result & "-" & w
    if grown.len > MaxSlugLength:
      break
    result = grown
  if result.len == 0:
    result = FallbackSlug

func taskFileName*(id, slug: string): string =
  id & "-" & slug & ".md"

func idOfFileName*(name: string): Option[string] =
  ## The id a task file is named for, or none when `name` is not named like a
  ## task.
  if not name.endsWith(".md"):
    return
  let stem = name[0 ..^ 4]
  if stem.len < IdLength + 2 or stem[IdLength] != '-':
    return
  let id = stem[0 ..< IdLength]
  if isValidId(id) and isValidSlug(stem[IdLength + 1 ..^ 1]):
    some(id)
  else:
    none(string)

proc isTimestamp*(s: string): bool =
  s.len == 20 and catch(parse(s, TimestampFormat, utc())).isOk

proc timestampOf*(t: Time): string =
  t.utc.format(TimestampFormat)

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
    if key in fields and fields[key].isNull:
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
  var draft = Draft(title: ?lineIn(fields["title"], "title"), body: body)
  if "source" in fields and not fields["source"].isNull:
    draft.source = ?enumIn(fields["source"], "source", Source)
  if "origin" in fields:
    draft.origin = some(?lineIn(fields["origin"], "origin"))
  if "related" in fields:
    draft.related = ?linesIn(fields["related"], "related")
  if "done_when" in fields:
    draft.doneWhen = ?linesIn(fields["done_when"], "done_when")
  ok(draft)

func newTask*(draft: Draft, id, now: string): Task =
  ## The open task `draft` becomes, created `now`.
  Task(
    id: id,
    title: draft.title,
    status: stOpen,
    created: now,
    updated: now,
    source: draft.source,
    origin: draft.origin,
    related: draft.related,
    doneWhen: draft.doneWhen,
    body: draft.body,
  )

func readsAsOtherThanText(s: string): bool =
  s.toLowerAscii in ["null", "~", "true", "false", "yes", "no", "on", "off", "y", "n"] or
    catch(parseFloat(s)).isOk or catch(parseInt(s)).isOk or
    (s.toLowerAscii.startsWith("0x") and catch(parseHexInt(s)).isOk) or
    (s.toLowerAscii.startsWith("0o") and catch(parseOctInt(s)).isOk)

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

proc readTask*(path: string): Result[Task, string] =
  ## The task in the file at `path`, whose name must carry its id. Errors name
  ## the file.
  let name = extractFilename(path)
  let maybeId = idOfFileName(name)
  if maybeId.isNone:
    return err(path & ": not named like a task, <id>-<slug>.md")
  let raw = ?readFileContents(path).mapErr(e => path & ": " & e)
  let task = ?parseTask(raw).mapErr(e => path & ": " & e)
  if task.id != maybeId.get:
    return err(path & ": id: '" & task.id & "' does not match the file name")
  ok(task)
