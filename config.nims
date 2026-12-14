switch("styleCheck", "error")

# Each checkout builds into its own nimcache/, not the shared ~/.cache/nim:
# worktrees that build the same file side by side would clobber each other.
switch("nimcache", thisDir() & "/nimcache/" & projectName())

# begin Nimble config (version 2)
--noNimblePath
when withDir(thisDir(), system.fileExists("nimble.paths")):
  include "nimble.paths"
# end Nimble config
