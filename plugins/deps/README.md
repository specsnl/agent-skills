# Deps plugin

Dependency updates and health checks for any Specs project, whatever the stack: PHP (Composer), Go (modules, the Go
version, Hugo modules), Node (npm, pnpm, yarn), Docker images, GitHub Actions and Dependabot. Specs projects follow the Specs
templates and conventions (the Laravel template, `specsnl/specs-go-cli-template`, Specsnl image naming).

## Installation

Claude: `claude plugin install deps@specs`

It builds on the `code` plugin (`executing-commands`, `autonomous-execution`) and the `github` plugin
(`ci-green-check`, `create-commit`, `create-pr`).

## Skills

**update-project**:  
Update the dependencies of a project in isolated commits and open one pull request: the language dependencies
(Composer, Go modules, Hugo modules, Node packages), the Go and Node package manager versions, Docker images and the
tool versions pinned in Dockerfiles (with their version-source comments, kept-in-step pairs, other registries and
digest pins), GitHub Actions with their tool version inputs and runner images, and the Dependabot coverage. Failing
updates are fixed or held back, never silenced, and earlier `vendor-updates` PRs are replaced. The ecosystem-specific
parts live in its layer files: `references/composer.md`, `references/go.md` and `references/node.md`.

Claude: `/deps:update-project`

**project-health-check**:  
Analyse the dependency health of a project without changing it, for every ecosystem it has (Composer, Go modules,
Node packages): security audits, available minor and patch updates, a deep analysis of major upgrades (version path,
usage footprint, blockers, replacements, suggested upgrade groups), dependency reduction, end-of-life status and
staleness. Writes a Markdown report to `.ai/reports/` and summarizes it. The ecosystem-specific parts live in its
layer files: `references/composer.md`, `references/go.md` and `references/node.md`.

Claude: `/deps:project-health-check`
