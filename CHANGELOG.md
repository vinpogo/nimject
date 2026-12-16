# Changelog

## [0.0.6] - 2026-12-16

### Commits
- test: keep the plugin checks independent of the caller's environment
- fix(harvest): never file again a todo whose task was closed and not committed
- fix(hook): drop capture records and filed marks no longer needed at session start
- test: give each suite run a test directory of its own
- docs: list lifecycle.nim among the core modules in AGENTS.md
- fix(cli): take every word after -- as an argument
- fix(show): print a task file byte for byte, whatever newlines it ends with
- fix(ids): cut an overlong first word in the slug instead of falling back to task
- fix(taskformat): read an empty list or empty quoted string as an absent optional key
- fix(taskformat): quote every value a YAML reader could take for something other than text
- fix(harvest): ignore a whole TaskUpdate whose status is unknown
- fix(harvest): drop leading whitespace-only lines from a body

## [0.0.5] - 2026-12-16

### Commits
- feat(hook): file each todo as a task while the session runs

## [0.0.4] - 2026-12-15

### Commits
- fix(plugin): follow nimject releases and say when nimject lacks hook
- perf(hook): look up the repository root once on SessionStart
- feat(hook): ask agents without todo tools to file undone work by hand
- chore: file tasks from the codebase review

## [0.0.3] - 2026-12-15

### nix
- Installing nimject through the Nix flake no longer runs its test suites, so the build takes seconds instead of minutes.

### Commits
- perf(nix): skip the test suites when building the package
- chore: name 0.0.2 as the first release with nimject hook

## [0.0.2] - 2026-12-15

### Commits
- fix: show init's path relative to the repository root
- fix: never give a new task the id of a closed one
- feat: ship a Claude Code plugin with a tasks skill and hooks
- docs: install from npm, nix or the releases now that v0.0.1 is out

## [0.0.1] - 2026-12-15

### Commits
- feat: parse and write task files
- build: add nix flake and justfile
- chore: license under GPL-3.0-or-later
- chore: remove stupid hook
- feat: add init command
- feat: add tasks with nimject add
- refactor: layer core, store and commands, and make effects data
- feat: one JSON shape for tasks
- build: keep the nim cache inside each checkout
- feat: lint the task directory
- test: drop an unused import
- feat: move tasks through their lifecycle
- feat: list and show tasks
- feat: --dry-run for every command
- feat: reconcile open tasks against git history
- docs: specify the transcript shape harvest reads
- chore: rewrite the harvest task in canonical form
- ci: test, package and release through GitHub Actions and npm
- feat: lint and refuse related entries outside the repository
- chore: file a task for init's absolute path
- docs: write the README
- feat: show closed tasks from git history
- docs: point the README to show for closed tasks
- test: drop an unused import from the CLI suite
- docs: settle harvest's open questions
- chore: note the baseline tag in the release task
- feat: harvest unfinished todos from Claude Code transcripts
- build: give the flake's tests their fixtures
- ci: provide unzip on Windows runners for setup-nim-action
- ci: check out symlinks as plain files on Windows runners
- ci: smoke test the npm package on Node 24
