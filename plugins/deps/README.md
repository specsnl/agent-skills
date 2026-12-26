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
digest pins), GitHub Actions with their tool version inputs and runner images, the Dependabot coverage and the
copyright year. In a repository that publishes its own actions or reusable workflows, it also updates those and bumps
the references to its own next version; creating the tag stays a post-merge task. Repositories whose product is a Docker image (the `docker-image` topic) get one commit per base image,
tool or extension, with their download checksums, OS package pins, runtime compatibility (PECL, `engines`, the Node.js
LTS major), generated Dockerfiles and changelog line, checked by building every image. That includes the Specsnl PHP
image repositories, with the PHP-specific rules of the `php-images` skill of the `docker` plugin. Failing updates are fixed or held back, never silenced, and earlier
`vendor-updates` PRs are replaced. The ecosystem-specific parts live in its layer files: `references/composer.md`,
`references/go.md`, `references/node.md` and `references/docker-image.md`.

Claude: `/deps:update-project`

**project-health-check**:  
Analyse the dependency health of a project without changing it, for every ecosystem it has (Composer, Go modules,
Node packages): security audits, available minor and patch updates, a deep analysis of major upgrades (version path,
usage footprint, blockers, replacements, suggested upgrade groups), dependency reduction, end-of-life status and
staleness. Writes a Markdown report to `.ai/reports/` and summarizes it. The ecosystem-specific parts live in its
layer files: `references/composer.md`, `references/go.md` and `references/node.md`.

Claude: `/deps:project-health-check`
