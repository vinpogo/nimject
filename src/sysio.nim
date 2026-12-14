## Filesystem, process and CLI primitives. Whatever can fail answers with a
## Result rather than raising.

import std/[os, osproc, streams, sugar, sysrand]
import results
export
  os.`/`, os.parentDir, os.extractFilename, os.isAbsolute, os.splitFile,
  os.relativePath, os.lastPathPart, os.changeFileExt

type CommandResult* = object
  output*: string
  errorOutput*: string ## Empty when the command ran with `mergeErrors`.
  exitCode*: int

const ExecutablePermissions = {
  fpUserRead, fpUserWrite, fpUserExec, fpGroupRead, fpGroupExec, fpOthersRead,
  fpOthersExec,
}

proc readFileContents*(path: string): Result[string, string] =
  catch(readFile(path)).mapErr(e => e.msg)

proc writeFileContents*(path, contents: string): Result[void, string] =
  catch(writeFile(path, contents)).mapErr(e => e.msg)

proc pathExists*(path: string): bool =
  fileExists(path) or dirExists(path)

proc fileAt*(path: string): bool =
  fileExists(path)

proc directoryAt*(path: string): bool =
  dirExists(path)

proc makeDirectory*(path: string): Result[void, string] =
  catch(createDir(path)).mapErr(e => e.msg)

proc deleteFile*(path: string): Result[void, string] =
  catch(removeFile(path)).mapErr(e => e.msg)

proc makeExecutable*(path: string): Result[void, string] =
  catch(setFilePermissions(path, ExecutablePermissions)).mapErr(e => e.msg)

proc regularFilesIn(directory: string): seq[string] =
  for entryKind, entryPath in walkDir(directory):
    if entryKind == pcFile:
      result.add(entryPath)

proc filesIn*(directory: string): Result[seq[string], string] =
  catch(regularFilesIn(directory)).mapErr(e => e.msg)

proc collect(process: Process, mergeErrors: bool): CommandResult =
  process.inputStream.close()
  result.output = process.outputStream.readAll()
  if not mergeErrors:
    result.errorOutput = process.errorStream.readAll()
  result.exitCode = process.waitForExit()

proc runCommand*(
    command: string, arguments: seq[string], mergeErrors = false
): Result[CommandResult, string] =
  ## Started directly, not through a shell. Kept apart, stderr is read only
  ## once stdout has closed, so a command filling the stderr pipe first would
  ## block: fine for one that only reads, while one running user code - a `git
  ## commit` and its hooks - needs `mergeErrors`.
  let options =
    if mergeErrors:
      {poUsePath, poStdErrToStdOut}
    else:
      {poUsePath}
  let process = ?catch(startProcess(command, args = arguments, options = options))
    .mapErr(e => e.msg)
  let collected = catch(process.collect(mergeErrors)).mapErr(e => e.msg)
  discard catch(process.close())
  collected

proc currentDirectory*(): Result[string, string] =
  catch(getCurrentDir()).mapErr(e => e.msg)

proc realPath*(path: string): Result[string, string] =
  ## Absolute, with every symlink resolved. The path must exist.
  catch(expandFilename(path)).mapErr(e => e.msg)

proc cliArgs*(): seq[string] =
  commandLineParams()

proc executablePath*(): string =
  getAppFilename()

proc writeError*(message: string) =
  stderr.writeLine(message)

proc readStdin*(): Result[string, string] =
  catch(stdin.readAll()).mapErr(e => e.msg)

proc randomBytes*(count: int): Result[seq[byte], string] =
  ## From the operating system's source of randomness.
  catch(urandom(count)).mapErr(e => e.msg)
