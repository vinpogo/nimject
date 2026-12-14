---
id: 14wv0
title: Release static binaries through npm and nix
status: open
created: 2026-12-14T17:11:43Z
updated: 2026-12-14T20:03:56Z
source: conversation
done_when:
  - the GitHub repository vinpogo/nimject exists and CI is green on main
  - npm trusted publishing is set up for @vingy/nimject and the release workflow
  - the baseline tag v0.0.0 is pushed, so nimver has a release to count from
  - the first tagged release publishes binaries for every target and the npm package
---
## Done
The workflows, the npm package and its launcher are in place and checked
locally: actionlint and shellcheck pass, `just smoke-npm` installs the packed
package and files a task with it, the release's static Linux flags give a
statically linked binary that runs with an empty environment, and every
release target passes `nim check`. What is left needs GitHub and npm.

## Sketch
- Create the repository and push `main`; CI runs `tests.yml`.
- On npmjs.com, add a trusted publisher for `@vingy/nimject`: repository
  `vinpogo/nimject`, workflow `release.yml`. The first publish of a new
  package may need a token instead, if npm does not allow trusted
  publishing before the package exists.
- `git tag v0.0.0 <first commit or today's main>`, push it, then
  `just bump` and `git push --follow-tags`.
