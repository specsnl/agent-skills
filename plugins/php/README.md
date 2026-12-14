# PHP plugin

The PHP support of these plugins now lives in cross-language skills with a PHP reference:
`code:executing-commands`, `github:ci-green-check`, `deps:update-project` and `deps:project-health-check`. They work
for any PHP project — Laravel and Symfony apps, Composer packages, plain-PHP services — and follow the Specs
conventions (Taskfile, `ghcr.io/specsnl/*` images) in Specs projects. This plugin keeps the old names as aliases, so
existing commands, skills and prompts keep working. The aliases will be removed in a later release
([#105](https://github.com/specsnl/agent-skills/issues/105)); prefer the new names.

## Installation

Claude: `claude plugin install php@specs`

## Skills

**executing-commands**:  
Alias of the `executing-commands` skill and its PHP reference in the [`code@specs`](../code/README.md) plugin, which
decides how project commands run (a project task, the Compose wrapper, Docker Compose, a pinned `docker run`, or the
host). Kept so skills and CLAUDE.md files that name `php:executing-commands` keep working.

**php-checks**:  
Alias of the PHP reference of the `ci-green-check` skill in the [`github@specs`](../github/README.md) plugin,
which runs the PHP quality tools of a project locally (code style, static analysis, tests, Rector, audits and the
markdown linter). Kept so skills and prompts that name `php-checks` keep working.

## Commands

**project-health-check**:  
Alias of the `project-health-check` skill of the [`deps@specs`](../deps/README.md) plugin, which analyses the
dependency health of PHP, Go and Node projects without changing them. Kept so `/php:project-health-check` keeps
working; prefer `/deps:project-health-check`.

Claude: `/php:project-health-check`

**update-project**:  
Alias of the `update-project` skill of the [`deps@specs`](../deps/README.md) plugin, which updates the
dependencies of PHP, Go and Node projects in isolated commits. Kept so `/php:update-project` keeps
working; prefer `/deps:update-project`.

Claude: `/php:update-project`
