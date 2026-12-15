---
id: whybp
title: Tie the Claude Code plugin to nimject releases
status: open
created: 2026-12-15T14:50:14Z
updated: 2026-12-15T14:50:14Z
source: conversation
related:
  - plugin/.claude-plugin/plugin.json
  - .claude-plugin/marketplace.json
  - .nimver/config.ini
done_when:
  - an installed plugin never runs a nimject command the installed binary lacks, or says clearly when it does
---
## Why
`plugin.json` has no `version`, so an installed plugin tracks the commits of
the default branch, while the binary comes from a release. A hook that needs
a command newer than the binary on the PATH fails at every session start
(`nimject hook` itself only exists from the release after 0.0.1).
`claude plugin validate` warns about the missing version.

## Sketch
Let `just bump` (nimver) set `version` in `plugin/.claude-plugin/plugin.json`
alongside nimject.nimble and package.json, or point the marketplace entry at
the release tag.
