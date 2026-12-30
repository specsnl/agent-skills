# Deps plugin

Dependency updates and health checks for any Specs project, whatever the stack: PHP (Composer), Go (modules, the Go
version, Hugo modules), Node (npm, pnpm, yarn), Docker images, GitHub Actions and Dependabot. Specs projects follow the Specs
templates and conventions (the Laravel template, `specsnl/specs-go-cli-template`, Specsnl image naming).

## Installation

Claude: `claude plugin install deps@specs`

It builds on the `code` plugin (`executing-commands`, `autonomous-execution`) and the `github` plugin
(`ci-green-check`, `create-commit`, `create-pr`).

## Requirements

A skill that misses a tool takes the fallback named below or in the skill itself, or skips that part and reports
it (see the `code:autonomous-execution` skill).

| Tool                                                                                 | Needed for                                                                                                                                                                                                                                                                                                                                                                                                                                           |
|--------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `git`                                                                                | Both skills                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| [`gh`](https://cli.github.com/), logged in (`gh auth login`)                         | `update-project`: the open pull requests, release and tag lookups, and the pull request it opens. `project-health-check`: release notes and archived repositories. Without it, both skills look up public repositories through `curl` and `git`, and `update-project` pushes the branch and reports the command that opens the pull request, leaves the pull requests of earlier runs open and doesn't update the actions of workflows in a lockfile |
| A [GitHub MCP server](https://github.com/github/github-mcp-server)                   | Optional, only used without `gh`: both skills read private repositories through it, and `update-project` opens its pull request and closes those of earlier runs. It can't replace `gh` for a workflow lockfile                                                                                                                                                                                                                                      |
| [Docker](https://docs.docker.com/get-started/get-docker/)                            | Both skills: package managers and language toolchains run in containers (the `code:executing-commands` skill). `update-project` also lists image tags and digests with `crane` through `docker run`, and builds changed images                                                                                                                                                                                                                       |
| [`jq`](https://jqlang.org/)                                                          | `update-project`, to read the Compose project name and volumes                                                                                                                                                                                                                                                                                                                                                                                       |
| [`gh-actions-lock`](https://github.com/github/gh-actions-lock), an extension of `gh` | `update-project`, only in a repository with a workflow lockfile (`.github/workflows/actions.lock`). When it is missing, the skill installs it in a temporary directory for that run; when that fails, or without `gh`, the actions of the locked workflows are not updated                                                                                                                                                                           |
| `curl`                                                                               | Both skills, to list Go module versions on `proxy.golang.org` and to read end-of-life dates from `endoflife.date`; without the dates, `update-project` records "end of life not checked"                                                                                                                                                                                                                                                             |
| `sha256sum` or `shasum`                                                              | `update-project`, to compute the checksum of a pinned tool in a Dockerfile                                                                                                                                                                                                                                                                                                                                                                           |
| [Task](https://taskfile.dev/)                                                        | Both skills, when the project has a Taskfile                                                                                                                                                                                                                                                                                                                                                                                                         |

## Skills

**update-project**:  
Update the dependencies of a project in isolated commits and open one pull request: the language dependencies
(Composer, Go modules, Hugo modules, Node packages), the Go and Node package manager versions, Docker images and the
tool versions pinned in Dockerfiles (with their version-source comments, kept-in-step pairs, other registries and
digest pins), GitHub Actions with their tool version inputs and runner images, the Dependabot coverage and the
copyright year. In a repository with a workflow lockfile (`.github/workflows/actions.lock`), the locked workflows are
re-locked in the same commit as their action updates. An image tag that names an OS release moves to the newest one
its version is published with (`16-bookworm` → `16-trixie`). Images of stateful services (databases, caches, queues, search engines) stay on their
major version, no pin moves to a release line that is end of life, and the `ignore` rules of the Dependabot config
are followed; every pin held back this way is reported with the newer versions that are available and how long its
current line is supported. In a repository that publishes its own actions or reusable workflows, it also updates those and bumps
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
