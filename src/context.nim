## What a command takes from the world it runs in, besides the files it reads.
## Given whole, so that a test can give another: a fixed time, fixed random
## bytes, a string for stdin, an environment.

import std/times
import results
import ./sysio
import ./core/[ids, task]

type Context* = object
  workingDir*: string
  now*: string ## The time of this run as a timestamp, the same for all of it.
  randomBytes*: RandomBytes
  readStdin*: proc(): Result[string, string]
  environment*: proc(name: string): string ## Empty when the variable is not set.

proc systemContext*(): Result[Context, string] =
  ok(
    Context(
      workingDir: ?currentDirectory(),
      now: timestampOf(getTime()),
      randomBytes: sysio.randomBytes,
      readStdin: sysio.readStdin,
      environment: sysio.environmentVariable,
    )
  )
