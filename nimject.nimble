# Package

version       = "0.0.2"
author        = "vingy"
description   = "Tasks for coding agents, kept as Markdown files in the repository"
license       = "GPL-3.0-or-later"
srcDir        = "src"
bin           = @["nimject"]


# Dependencies

requires "nim >= 2.2.12"
requires "results >= 0.5.1"
requires "yaml >= 2.3.0"


# Build tasks

task buildBinary, "Compile the native binary into dist/":
  mkDir "dist"
  exec "nim c -d:release --opt:speed -d:NimblePkgVersion:" & version &
    " --hints:off --path:src " & getEnv("NIMJECT_NIMFLAGS") & " -o:dist/nimject src/nimject.nim"
