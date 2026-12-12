# Deps plugin

Dependency updates for any Specs project, whatever the stack: PHP (Composer), Go (modules, the Go version, Hugo
modules), Node (npm, pnpm, yarn), Docker images, GitHub Actions and Dependabot. Specs projects follow the Specs
templates and conventions (the Laravel template, `specsnl/specs-go-cli-template`, Specsnl image naming).

## Installation

Claude: `claude plugin install deps@specs`

It builds on the `code` plugin (`executing-commands`, `autonomous-execution`) and the `github` plugin
(`ci-green-check`, `create-commit`, `create-pr`). PHP projects also need the `php` plugin (`executing-commands`,
`php-checks`).

## Skills

**update-project**:  
Update the dependencies of a project in isolated commits and open one pull request: the language dependencies
(Composer, Go modules, Hugo modules, Node packages), the Go and Node package manager versions, Docker images and the
tool versions pinned in Dockerfiles (with their version-source comments, kept-in-step pairs, other registries and
digest pins), GitHub Actions with their tool version inputs and runner images, and the Dependabot coverage. Failing
updates are fixed or held back, never silenced, and earlier `vendor-updates` PRs are replaced. The ecosystem-specific
parts live in its layer files: `references/composer.md`, `references/go.md` and `references/node.md`.

Claude: `/deps:update-project`
