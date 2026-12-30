---
name: update-project
description: >
    Update the dependencies of a project in isolated commits and open one pull request: the language dependencies
    (Composer, Go modules, Node packages), the Go and Node package manager versions, Docker images and pinned tool
    versions, GitHub Actions and runner images, the Dependabot coverage and the copyright year. Works for PHP, Go
    and Node projects
    (and combinations) and for repositories that build a Docker image (one commit per base image or tool, with
    their checksums), and follows the Specs templates and conventions in Specs projects. Use when asked to update
    a project's dependencies, e.g. "/update-project", "update the dependencies", "run the vendor updates",
    "werk de dependencies bij".
---

# Goal

Perform a full dependency update of a project and open one pull request with an isolated commit per kind of
update. The project can be a PHP application or package (Laravel, Symfony, plain PHP), a Go module (a CLI, a service,
a library), a Node project, or a combination (e.g. a Go service with a frontend), a repository whose product is a
Docker image, a Specs project or a third-party repository.

Specs projects keep the Specs way of working: `task` targets, the Specs templates (the Laravel template for PHP,
[`specsnl/specs-go-cli-template`](https://github.com/specsnl/specs-go-cli-template) for Go), Specsnl image naming
and the `github:create-pr` title rules. For any other project, use whatever the project already uses.

Invoke the `code:executing-commands` skill before running any project command, with the reference of each stack
the project has (PHP, Go, Node). It decides how commands run in this project: a `task` target first,
then the containers, and the host only as a last resort. Never run a package manager or language toolchain directly
on the host while a container route exists.

A phase or step that does not apply to the project (according to Phase 0) is skipped, not failed.

## Skills this one builds on

| Skill                       | When its plugin isn't installed                                                                                                                                                 |
|-----------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `code:executing-commands`   | Use its tier order: a task from `task --list`, the Taskfile's `dc:run:<service>` wrapper, `docker compose run --rm`, a pinned `docker run`, and the host only as a last resort. |
| `github:ci-green-check`     | Run `task checkall`, otherwise the project's scripts (composer scripts, `package.json` scripts) and the check steps of the CI workflows.                                        |
| `github:create-commit`      | `git commit` with the user's git identity as author and committer, without AI trailers.                                                                                         |
| `github:create-pr`          | Push the branch and run `gh pr create --base <default>` with the title and body from [Final State](#final-state).                                                               |
| `code:autonomous-execution` | The [Failure handling](#failure-handling) rules below.                                                                                                                          |
| `docker:php-images`         | Only for a Specsnl PHP image repository: the generic rules of the [Docker image](references/docker-image.md) layer, without the PHP-specific pins it lists.                     |

Recommend installing a missing plugin in the result (`claude plugin install <plugin>@specs`).

## Ecosystem layers

The phases below are generic. What differs per ecosystem lives in a **layer** file next to this one. Each detected
ecosystem's layer fills in the same parts: detection, Specs conventions, command reference, credentials, install
from the lock files, update steps and commits, checks, image rules, audit and outdated, Dependabot mapping and PR
body bullets.

| Layer                                      | Detected by                                                           | Covers                                                                                    |
|--------------------------------------------|-----------------------------------------------------------------------|-------------------------------------------------------------------------------------------|
| [Composer](references/composer.md)         | a tracked `composer.json`                                             | Composer dependencies, Specsnl PHP images                                                 |
| [Go](references/go.md)                     | a tracked `go.mod`                                                    | Go version, Go modules, tool dependencies, Hugo modules                                   |
| [Node](references/node.md)                 | a tracked `package.json` (not a vendored bundle)                      | the package manager version, the Node dependencies                                        |
| [Docker image](references/docker-image.md) | the `docker-image` topic, or a published image without an application | base images, tools with their checksums, OS packages, the manifests copied into the image |

Read the layer file of every ecosystem Phase 0 detects. A project without any of them still gets the generic phases
(Docker images, GitHub Actions, Dependabot). The Docker image layer is not an ecosystem but a kind of project: it
applies on top of the others, and runs the other layers on the manifests that a Dockerfile copies into the image.

## Failure handling

This skill never dead-ends: follow the `code:autonomous-execution` skill. Some phases describe a
fix to attempt first. When a phase still fails, **isolate it**: don't commit its changes (restore the files it
touched), continue with the next phase, and list it — with the error — in the PR body's
`## Decisions and skipped steps` section. Never get a phase green by weakening the checks: no baselines, no ignore
annotations (`@phpstan-ignore`, `@psalm-suppress`, `//nolint`, `eslint-disable`, …), no skipped tests, no relaxed
linter config. Skip the phase instead. A situation this skill doesn't describe is handled the same way, plus a
skill-gap issue.

## Commit Strategy

When committing changes at the end of each phase, only stage files that are directly related to that phase's
purpose. If other files have changed that are unrelated to the phase (e.g., a markdown file or documentation updated
as a side-effect of running a command), commit those separately with a descriptive commit message that reflects what
those changes actually are. Never bundle unrelated changes into a phase commit. Use the `github:create-commit` skill for every
commit.

Commit messages, the PR body and the report name the command that actually ran, not the Specs task name (e.g.
`composer run-script fix` rather than `task composer:script:fixstyle` when the project has no such task).

**Commit type.** The commit messages below are written as `<type>(deps): …` and `<type>(ci): …`. Take `<type>`
from the project's convention (Phase 0 step 7); the default is `chore`.

## Phase 0 --- Project Detection

Record what the project has before changing anything, so later phases can skip cleanly instead of failing. Use file
checks and `git ls-files` (which skips untracked directories like `vendor/` and `node_modules/`).

1. **Ecosystems.** Find the manifests with `git ls-files` (`composer.json`, `go.mod`, `go.work`, `package.json`, in
   any directory) and run the "Detect" section of each matching layer. Record per ecosystem what it found (e.g.
   framework, application or library, `<pm>`, modules). The Composer and Node layers update the manifest in the
   project root (Node workspaces through the root); list any other tracked `composer.json` or `package.json` in the
   report instead of updating it. The Go layer updates every module.

   Then run the "Detect" section of the [Docker image](references/docker-image.md) layer when the repository tracks a
   Dockerfile. In a Docker image project, the manifests a Dockerfile copies into the image are updated too, in their
   own directory. A Specsnl PHP image repository (`php<NN>`) also follows the "Updating the images" section of the
   `docker:php-images` skill.
2. **Specs project or not.** The project is a Specs project when any of these holds:
    - It uses `ghcr.io/specsnl/*` images (in a Dockerfile, a Compose file or a workflow), or `specsnl/*` actions
    (e.g. `specsnl/github-actions/...`) in its workflows.
    - It has a `specsnl` GitHub remote (`git remote -v` shows `github.com[:/]specsnl/`).
    - It has a Taskfile with the Specs `dc:run:*` wrapper plus the Specs tasks of one of its layers (the "Specs
    conventions" section of each layer, e.g. the `composer:*` namespace or the Go template's `tidy:check`).
3. **Compose files:** all Docker Compose files tracked in the repository, not just the root `compose.yml`. Compose
files can live in subdirectories and use variant names such as `compose.override.yml`, `compose.ci.yml` or
`docker/compose.dev.yml`. Find them with `git ls-files`, matching `compose.yml`, `compose.*.yml`,
`docker-compose.yml` and `docker-compose.*.yml`, plus their `.yaml` variants, in any directory. Note which
services sit behind a profile and which run without one (`docker compose --file … config --services` with and
without `--profile '*'`): only the latter are long-running services to start.
4. **Dockerfiles:** all Dockerfiles tracked in the repository. Find them with `git ls-files`, matching `Dockerfile`,
`*.Dockerfile` and `Dockerfile.*` in any directory (e.g. `php/Dockerfile`, `nginx/Dockerfile`,
`docker/app.Dockerfile`).
5. **Taskfile:** whether there is one, and which tasks it has (`task --list`). Note in particular whether `up`,
`refresh`, `checkall`, `build` (or `dc:build`) and `reset` exist, plus the tasks each layer lists. Older Specs
projects may use other names — use whatever `task --list` shows. For each missing one, note the project's equivalent
(see the Command reference below), or that there is none. Read a task before using it for an intent its name only
suggests: a `cleanup` task that runs `git clean` is never a "reset".
6. **Default branch:** `git symbolic-ref --short refs/remotes/origin/HEAD` (strip the `origin/` prefix), or
`gh repo view --json defaultBranchRef --jq .defaultBranchRef.name` when the symbolic ref is not set. Every phase
below refers to it as `<default>`; never assume `main`.
7. **Commit type:** the `commit-message.prefix` of the Dependabot config (`.github/dependabot.yml` or `.yaml`) when
its entries agree on one (e.g. `build` in the Go template); otherwise the type of the recent dependency commits on
`<default>` (`git log origin/<default> -50 --format=%s`, matching `<type>(deps):`); otherwise `chore`.
8. **GitHub access:** `gh auth status --active --hostname github.com`. When it fails, because `gh` is missing or not
logged in, the whole run follows [Without `gh`](#without-gh), including the steps above that call `gh`.

Summarize the findings in the output and continue; don't wait for a reply.

### Command reference

The phases below name the action; use the command that fits the project. The `task` targets are those of the Specs
templates: use one when `task --list` has it. Otherwise use the project's equivalent, found as described in "Specs
task names and project equivalents" of `code:executing-commands` (another task name, a script, a Makefile target, the
CI step), or the plain command from the last column. Run it through `code:executing-commands`, which decides whether
it runs in a container or on the host. Each layer adds its own rows.

| Action                      | Specs template task       | Other projects                                                    |
|-----------------------------|---------------------------|-------------------------------------------------------------------|
| Start the project           | `task up`                 | `docker compose up -d` (only with long-running Compose services)  |
| Install from the lock files | `task refresh`            | each layer's install                                              |
| Run the project checks      | `task checkall`           | the checks `github:ci-green-check` finds, with the layer's Checks |
| Rebuild local Docker images | `task build` / `dc:build` | `docker compose build --pull` (see Phase 4 step 6)                |
| Reset the environment       | `task reset`              | `docker compose down` followed by `docker compose up -d`          |

### Without `gh`

Only when `gh` is missing or not logged in. The run goes on with these replacements. Say so in the report, and
recommend installing [`gh`](https://cli.github.com/) and running `gh auth login`.

- **Default branch:** `git ls-remote --symref origin HEAD`.
- **`gh api <path>` on a public repository** (releases, a README, topics): `curl` with `https://api.github.com/<path>`.
  Without a login GitHub allows 60 requests per hour, so ask for each repository only once.
- **Tags**, and any version lookup once that limit is reached (HTTP 403 or 429):
  `GIT_TERMINAL_PROMPT=0 git ls-remote --tags --refs https://github.com/<owner>/<repo>`, which doesn't count towards
  it. Take the highest stable tag. A private repository only answers when git has credentials for it; otherwise list
  the pin as not checked.
- **A connected GitHub MCP server** (the tool names below are those of the official
  [`github/github-mcp-server`](https://github.com/github/github-mcp-server)) reads what the commands above can't: a
  private repository, or anything after the request limit. Use `get_latest_release`, `list_releases`, `list_tags` and
  `get_file_contents`, and `search_repositories` with `repo:<owner>/<repo>` and `minimal_output: false` for the topics,
  the default branch and whether it is archived. Prefer the commands for public repositories: their output can be
  filtered, while an MCP tool returns the whole file.
- **Workflow lockfile:** the actions of the locked workflows stay as they are, see
  [The workflow lockfile](#the-workflow-lockfile).
- **Pull requests with a GitHub MCP server:** find the PRs of earlier runs with `list_pull_requests` (`state: open`,
  `base: <default>`, `fields: ["number", "head"]`), with the branch names of Phase 1 step 4 and only when
  `head.repo.full_name` is this repository. At the end, push the branch with `git push -u origin <branch>` and open the
  PR with `create_pull_request`, following the title and body rules of [Final State](#final-state). Then replace each
  earlier PR: `add_issue_comment` with the comment from Final State, and `update_pull_request` with `state: closed`.
  When the PR can't be opened (e.g. a read-only server), close nothing and continue as without a server.
- **Pull requests without one:** the PRs of earlier runs can't be listed or closed, so replace none. At the end, push
  the branch with `git push -u origin <branch>`, and don't invoke `github:create-pr`. Write the PR body from
  [Final State](#final-state) to a file outside the repository, and end the report with the title and the command that
  opens the PR: `gh pr create --base <default> --head <branch> --title "<title>" --body-file <file>`. When the push
  fails too, keep the local branch and put the push command in front of it.

## Phase 1 --- Repository Safety Checks

Never touch the user's own work: uncommitted changes, local `<default>` and branches with unique commits stay as
they are. Record every choice made here in the PR body.

1. Synchronize with remote: `git fetch --prune`
2. Choose the source branch: **`origin/<default>`**. Compare local `<default>` with it:
    - Up to date, or behind: use `origin/<default>`. Local `<default>` is left as it is.
    - Ahead or diverged: this happens when testing locally — local `<default>` has commits not yet pushed. Use
    `origin/<default>` and record that the local commits are not included. Only when someone can answer (see
    `code:autonomous-execution`), offer local `<default>` as the alternative, with `origin/<default>` as the
    recommended option. **Choosing local `<default>` allows you to test iterations without pushing to the
    remote**, but may lead to merge conflicts later if the remote branch has commits the local branch doesn't know
    about.
3. Choose the branch name: `vendor-updates`, unless that name is taken by work you must not touch:
    - On the remote: reuse `vendor-updates` only when it has no commits that aren't in the source branch (then the
    new branch fast-forwards it). Otherwise use `vendor-updates-<YYYY-MM-DD>` (add `-2`, `-3`, … when that exists
    too).
    - Locally: when fully merged into `<default>`, or without unique commits, delete and recreate it from the source
    branch. When it contains unique commits, leave it untouched and use the suffixed name.
4. Find the open PRs of earlier runs: open PRs against `<default>` from a `vendor-updates` or
`vendor-updates-<YYYY-MM-DD>[-<n>]` branch of this repository. This run replaces them (see [Final State](#final-state)),
so record their numbers. Leave out the PR of the branch chosen in step 3 when it is reused: pushing to it updates
that PR instead. When `gh` can't list the PRs, record it and continue without replacing any.

    ```bash
    gh pr list --state open --base <default> --limit 100 --json number,headRefName,isCrossRepository \
        --jq '.[] | select(.isCrossRepository | not)
                  | select(.headRefName | test("^vendor-updates(-[0-9]{4}-[0-9]{2}-[0-9]{2}(-[0-9]+)?)?$"))
                  | .number'
    ```

5. Prepare the branch from the source branch:
    - **Clean working tree** (no staged, unstaged or untracked changes): create or reset the branch from step 3 and
    check it out.
    - **Dirty working tree:** leave the changes untouched and run the whole update in a fresh worktree instead:
    `git worktree add -b <branch> <path> <source>` (e.g. a sibling directory `../<repo>-vendor-updates`). Run
    every later phase in that worktree. Before starting anything there, isolate its Docker environment from the main
    checkout (see [Worktree runs](#worktree-runs-isolate-the-docker-environment) in Phase 2). Once the branch is
    pushed, take down the stack this run started, as described there, and remove the worktree
    (`git worktree remove <path>`).
6. **Credentials.** Run the "Credentials" section of each layer (e.g. Composer's private repositories). A layer
whose credentials are missing skips its update and audit steps; the other layers and phases continue.

Always branch from the chosen source (see step 2).

## Phase 2 --- Environment Preparation

1. Invoke `code:executing-commands` to confirm how commands run in
this project (and, with a Taskfile, which task targets are available) before running any commands.
2. Start the project:
    - When the Taskfile has an `up` task: `task up`.
    - Otherwise, when the Compose files have long-running services (Phase 0 step 3): start them through
    `code:executing-commands`.
    - Libraries, and projects whose Compose services are all one-off tools behind a profile (as in the Go template),
    skip this step entirely.
3. Ensure the environment is refreshed, so all dependencies are installed according to their respective lock files
(and the frontend assets are rebuilt):
    - When the Taskfile has a `refresh` task: `task refresh`.
    - Otherwise run the "Install from the lock files" section of each layer through `code:executing-commands`.

When a step fails, try the next route `code:executing-commands` offers for it (e.g. Docker Compose when the task
fails for a reason outside the project). When the environment still can't be prepared, skip the Phase 3 steps that
run the project checks (the layers say which ones do) and all of Phase 4, continue with the others (the steps without
checks, GitHub Actions, Dependabot), and record why.

### Worktree runs: isolate the Docker environment

Only for a run in a worktree (Phase 1 step 5) of a project with Compose files. Compose names its containers,
networks, named volumes and built images after the *Compose project*. That name defaults to the directory name,
which differs per worktree, but a project can pin it (a top-level `name:` in a Compose file, or
`COMPOSE_PROJECT_NAME` in the environment or in the `.env`). With a pinned name the worktree drives the **same**
stack as the main checkout: a first `task up` that runs a one-time setup (e.g. `migrate:fresh`) or Phase 4's
`task reset` (which may run `down --volumes`) would wipe the user's local database, and `task build` would replace
their locally built images. So before step 2 above:

1. Give the worktree its own project name, whatever it resolves to now. A fresh worktree has no `.env` (git doesn't
carry untracked files over), so a name pinned there only shows up once `task up` has created the file, and by then
the one-time setup has run against that name. Read the main checkout's name
(`docker compose config --format json | jq -r .name` there, with the `-f` files the Taskfile passes, if any) and
export `COMPOSE_PROJECT_NAME=<name>-vendor-updates` for every command in the worktree: an exported value wins over
a `.env` and over a top-level `name:`. When the worktree has or gets a `.env` that pins the name, replace the value
there too (never edit the main checkout's `.env`).
2. Check that it took effect: the same command in the worktree prints the new name, and the Taskfile doesn't pass
its own `-p` / `--project-name` or set `COMPOSE_PROJECT_NAME` itself. Empty output or a failing command (e.g. a
required `.env` that doesn't exist yet) proves nothing: create the `.env` from the project's template without
starting anything (e.g. copy `.env.example`), set the name in it and check again. Count the name as unchanged when
that still prints no name. When the worktree's stack later fails to start because the main stack holds the published
ports, handle it as an environment that can't be prepared (above).
3. Compare the volumes: a volume with an explicit `name:` keeps that name under every project name. Run
`docker compose config --format json | jq -r '.volumes // {} | .[] | select(.external != true) | .name'` in both
checkouts; a name that both print is shared. Leave it shared when it only holds cache data (see below). Otherwise,
when that volume already exists (`docker volume inspect <volume>`), it holds the user's data: follow the rule of
step 4 for a stack that belongs to the main checkout.
4. When the name can't be changed, check whether the shared project already has resources:
`docker compose ps --all --quiet` and
`docker volume ls --quiet --filter label=com.docker.compose.project=<name>`. When either prints anything, the stack
belongs to the main checkout. Run no Compose command against it from the worktree: no `up`, `build`, `run`, `exec`,
`down` or reset, and no task that wraps one. `exec` runs in the main checkout's containers, whose bind mounts point
at the main checkout, so an update would change the user's files instead of the worktree's. Treat it as an
environment that can't be prepared (above), and run the steps that remain through a route of
`code:executing-commands` that doesn't use Compose (its plain `docker run`, which mounts the worktree). Skip a step
that has no such route, and record why. When both print nothing, continue, and record that the run used the main
checkout's Compose project.
5. At the end of the run, before removing the worktree, take down the stack this run started, from the worktree
(`task down`, or `docker compose down`). A run that started nothing (steps 3 and 4) takes nothing down: under the shared
name that command would stop and remove the main checkout's containers. Add `--volumes` only when the worktree had
its own project name and shared no volume name (step 3): only then were all of those volumes created by this run.
Read a `down` task first, and use `docker compose down` instead when it removes volumes that this run may not
remove. In the PR body, mention that locally built images may have been replaced when the run shared the project
name, or when a service with a `build:` sets an explicit `image:` (that tag doesn't depend on the project name).

A named cache volume (an `external: true` volume such as a shared Composer, npm or corepack cache, or the project's
own `cache` volume with the Go build and module caches) can be shared by several worktrees. When such a cache volume
isn't writable for the container user (e.g. it is owned by root and corepack or `go` can't create its cache
directory), run the project's preparation service when it has one (e.g. `volume-init`), otherwise change its owner
to the UID/GID the containers run as, without deleting anything:
`docker run --rm -v <volume>:/data alpine chown -R <uid>:<gid> /data`. Do this only for a volume that holds cache
data; record it in the PR body. Any other volume that isn't writable is an environment that can't be prepared.

## Phase 3 --- Ecosystem Dependencies

Run the "Update" section of each detected layer, in this order: [Composer](references/composer.md),
[Go](references/go.md), [Node](references/node.md), then the build-context manifests of the
[Docker image](references/docker-image.md#build-context-manifests-phase-3) layer. Each layer names its steps and
commits (e.g. the Go version, the Go modules, the `<pm>` version, the `<pm>` dependencies). Every step that updates
dependencies follows the same procedure:

1. **Update** with the layer's command.
2. **Run the project checks**, when the layer says so: `task checkall` in Specs projects, otherwise the checks the
   `github:ci-green-check` skill discovers (Taskfile, the layer's script runner, the CI workflows), with the layer's
   Checks section for the concrete tools (`github:ci-green-check` has a PHP and a Go reference). If any check
   fails, attempt to fix the issue, then re-run the checks to confirm resolution before proceeding:
    - Style issues: run the project's fixer or formatter (the layer names them), then fix what remains by hand.
      Re-run the checks after each attempt.
    - Static analysis and lint issues: fix the code. Don't add them to a baseline file, don't add ignore annotations
      and don't relax the linter config. Re-run the checks after each fix attempt.
    - Test failures: fix them. Don't skip tests. Re-run the checks after each fix attempt.
3. **Hold back the culprit** when the failures can't be fixed: find the dependency whose update causes them (restore
   the lock file and update in groups, re-running the failing check). Then update everything else and keep the
   culprit at its locked version, with the layer's hold-back command (a layer without one isolates the step
   instead). Commit what passes, and list each held-back
   dependency with the errors it caused in the PR body. When no culprit can be isolated, isolate the step instead (see
   [Failure handling](#failure-handling)).
4. **Commit.** Check git status for all changed or newly tracked files. Stage only files directly related to the
   step (the layer lists them) and commit with the layer's commit message. Commit any remaining unrelated files
   separately per logical group with a descriptive message (e.g. `docs: Updated AGENTS.md`).
5. If there are no changes, skip the commit and move on.

On failure, isolate the step (see [Failure handling](#failure-handling)); the other steps and layers continue.

## Phase 4 --- Docker Images and Pinned Tool Versions

1. **Scan** for pinned versions:
    - All Docker Compose files found in Phase 0 (`image:`).
    - All Dockerfiles found in Phase 0: the `FROM` lines (including every stage of a multi-stage build), images in
      `COPY --from=<image>` and `RUN --mount=from=<image>`, and `ARG` pins of tool versions (e.g.
      `ARG DOCKER_VERSION=29.8.0`) that have a version source (step 2).
    - `.github/workflows/*.yml`: every pinned image, e.g. `container:` and `services:` images (like `mysql:`),
      `uses: docker://<image>` steps, and images in `with:` inputs or `run:` scripts.
    - The Taskfiles, when they reference images (e.g. a `docker run` of a pinned tool image).
    - Leave out the references a layer claims (e.g. the `golang` images, which the Go layer bumps together with
      `go.mod` in Phase 3), and apply the image rules of each layer. The Specsnl PHP image rules of the Composer
      layer ("Image rules" in `references/composer.md`) apply to every `ghcr.io/specsnl/php*` reference, also in a
      project without a `composer.json`.
2. **Find the version source** of each pin, in this order:
    1. **A version-source comment.** A comment directly above the pin that points at where its versions are
       published, e.g. `# Latest version: https://hub.docker.com/_/golang/tags` (the Go template has one above every
       pin). Use that source, through its API where there is one:
        - `hub.docker.com/_/<image>/tags` →
          `https://hub.docker.com/v2/repositories/library/<image>/tags?page_size=100&ordering=last_updated`
        - `hub.docker.com/r/<namespace>/<image>/tags` →
          `https://hub.docker.com/v2/repositories/<namespace>/<image>/tags?page_size=100&ordering=last_updated`
        - `github.com/<owner>/<repo>/releases[/latest]` → `gh api repos/<owner>/<repo>/releases/latest --jq .tag_name`
        - `github.com/<owner>/<repo>/tags` → `gh api repos/<owner>/<repo>/tags`
        - `api.github.com/repos/<owner>/<repo>/releases/latest` → the same `gh api` call
        - `www.npmjs.com/package/<name>` → `https://registry.npmjs.org/<name>/latest` (`.version`)
        - `pypi.org/project/<name>` → `https://pypi.org/pypi/<name>/json` (`.info.version`)
        - `pecl.php.net/package/<name>` → `https://pecl.php.net/rest/r/<name>/allreleases.xml` (every release with
          its stability, newest first; see "Compatibility with the runtime" in the
          [Docker image](references/docker-image.md#compatibility-with-the-runtime) layer for the PHP requirement)
        - any other page (e.g. a download directory such as `download.docker.com/linux/static/stable/`) → fetch it
          and read the newest stable version from it
    2. **Docker Hub images** (no registry host, or `docker.io`; e.g. `mysql`, `redis`, `axllent/mailpit`): the
       Docker Hub tags API from the list above.
    3. **`ghcr.io/<owner>/<repo>[/...]` images:** the GitHub Releases API of `<owner>/<repo>`, when that repository
       publishes releases.
    4. **Any other registry** (`gcr.io`, `quay.io`, `cgr.dev`, `registry.gitlab.com`, …), and the fallback for the
       sources above: list the tags with `crane` through a pinned `docker run`:
       `docker run --rm gcr.io/go-containerregistry/crane:<version> ls <registry>/<repository>` (`<version>`: the
       latest release of `google/go-containerregistry`).
    5. An `ARG` pin without a version-source comment is not bumped: list it in the Phase 8 summary as "not checked
       (no version source)".
3. **Pick the version.** The latest stable version (no `rc`, `beta`, `alpha`, `dev`, `nightly` or `preview`) that
   matches the current **flavour** and **precision** of the pin: keep suffixes such as `-alpine`, `-slim`, `-fpm`,
   `-musl` or `-non-root` (only the OS release in a flavour moves, see below), and keep the number of version
   components (`8.0-bookworm` stays a minor tag, `1.38.0-musl` stays a patch tag). Floating tags (`latest`, `stable`,
   `lts`) stay as they are, apart from a layer's migration rules.
    - **Tag shapes:** a flavour can also come first (`light-1.16.3` keeps `light-`), and a tag can carry more than
      one version (`3.14.11-alpine3.25`, `trixie-20261123-slim`). Pick the newest *published* tag with the same
      shape, never a constructed one; a date stamp moves to the newest date with the same codename and suffix.
    - **The OS release in a flavour moves.** A flavour that names a release of the OS the image is built on
      (`-bookworm`, `-slim-bookworm`, `-noble`, `-alpine3.22`) moves to the newest stable release of that OS: when
      `postgres:16-bookworm` and `postgres:16-trixie` both exist, the pin becomes `postgres:16-trixie`. Pick the
      version first, among the tags of every release of that OS, then take the newest OS release that version is
      published with. The OS release also moves when the version stays where it is (already the latest, a stateful
      service on its major, an ignored update type). The OS itself and the rest of the flavour stay: Debian doesn't
      become Alpine, and `-slim-bookworm` becomes `-slim-trixie`.
        - Order the releases with endoflife.date (`https://endoflife.date/api/v1/products/<product>/` for `debian`,
          `ubuntu` and `alpine-linux`: the `codename` or `name` and the `releaseDate` of each release). Take only a
          release it lists as released, never Debian testing or `sid`, or Alpine `edge`. When the lookup fails,
          keep the OS release and record it.
        - Never go back to an older OS release, and never construct a tag: when the picked version has no tag with
          a newer OS release, the flavour stays.
        - The codename of an OS image itself (`debian:trixie-slim`) is its version, not a flavour: this rule
          doesn't apply to it.
        - A new OS release brings new system libraries. When the rebuild (step 6) or the checks fail because of it
          (e.g. a Dockerfile built on the image installs an `apt` package that no longer exists), keep the old
          release for that pin and report the newer one.
        - Name every OS release move in the PR body's `## Decisions and skipped steps`. For a PostgreSQL image on
          Debian or Ubuntu, add what it means for existing data: the new release has a newer glibc, so a volume
          created on the old one reports a collation version mismatch until its databases are reindexed or the
          volume is recreated.
    - **Version comparison:** compare the found version with the current version. If the new version is **lower**
      than the current version, use the following concrete fallbacks:
        - For Docker Hub images: query the tags endpoint directly sorted by last_updated (step 2). Pick the
          latest stable tag that matches the current flavour.
        - For `ghcr.io` images: try the GitHub Releases API as the fallback, then `crane ls`.
        - If you still cannot find a version **equal to or newer** than the current one, record this discrepancy in
          the report and skip updating that pin.
    - **Stateful services stay on their major.** The image of a service that keeps the project's data, i.e. a
      database, cache, queue or search engine (e.g. `mysql`, `mariadb`, `postgres`, `mongo`, `redis`, `valkey`,
      `memcached`, `rabbitmq`, `kafka`, `elasticsearch`, `opensearch`, `meilisearch`, and an image built on one, such
      as `postgis/postgis` or `pgvector/pgvector`), stays on its current major version, wherever it is pinned (a
      Compose service, a workflow's `services:`, a `FROM` line). A new major often can't read the data directory of
      the previous one, so existing local volumes break without a data migration, and the pin usually mirrors the
      version that runs in production. Pick the latest stable version within the current major, with the same
      flavour and precision; a major tag (`postgres:17-alpine`) stays as it is. In a tag with more than one version,
      this goes for the version of the service (`postgis/postgis:17-3.5` and `pgvector/pgvector:0.8.1-pg17` stay on
      PostgreSQL 17). Report every newer major as a suggestion (see "Report what was held back" below). Moving to
      it is a project of its own. This is an expected outcome, not a skill gap.
    - **Never move to an end-of-life line.** endoflife.date lists the release lines of a product and when they end:
      `https://endoflife.date/api/v1/products/<product>/`, where `<product>` is usually the image name (`postgres`
      is `postgresql`, `mongo` is `mongodb`, `kafka` is `apache-kafka`, `node` is `nodejs`). Each entry in
      `.result.releases` is a line: its `name` is the version prefix (`17`, `8.4`), `isEol` tells whether it has
      ended and `eolFrom` when. Look a product up when the pick is on another line than the pin (a new major or
      minor series), and for every pin that is held back (see "Report what was held back" below).
        - When the line of the pick is end of life, take the newest published tag with the same shape on a line
          that isn't. This happens when the newer lines are only published with another flavour (e.g. the image
          stopped publishing `-alpine` tags, so the newest one belongs to a line that has ended).
        - When there is no such tag above the current line, stay on the current line, on its latest release, and
          report the newer lines, with the flavour they need, as a suggestion.
        - When the current line itself is end of life and the pin can't leave it (a stateful service, an `ignore`
          rule, no tag with the same shape), say so at the top of `## Decisions and skipped steps`.
        - A product endoflife.date doesn't list (a 404) and a lookup that fails skip this check: record "end of
          life not checked" for that pin.
    - **Dependabot `ignore` rules count.** An `ignore` entry in the project's Dependabot config is the project's own
      decision not to take an update. Look in the `updates` entry that covers the file of the pin (`docker` for a
      Dockerfile, `docker-compose` for a Compose file, matched by directory as in Phase 6 step 3) for an entry whose
      `dependency-name` matches the image (it can hold a `*` wildcard), and pick the newest version it still allows:
      with `update-types: ["version-update:semver-major"]` the pin stays on its major, with
      `version-update:semver-minor` as well on its minor; `versions` rules out the listed versions and ranges; an
      entry with only a `dependency-name` holds the image back completely, its OS release included. The same image
      pinned in a file Dependabot doesn't cover (e.g. a workflow's `services:`) follows the same entry, so the pins
      stay in step. An ignored update is still reported, like the major of a stateful service (see the next rule).
    - **Report what was held back.** Every pin that the stateful, end-of-life or `ignore` rule keeps below the
      newest version is listed in Phase 8 and in the PR body's `## Decisions and skipped steps`, whatever the
      reason, with:
        - the rule that held it back (a stateful service, the `ignore` rule, an end-of-life line);
        - the newer versions that are available: the newest version of each newer line, in the shape of the pin
          (`18 and 19 are available`), and the newest version within the current line when the pin stays behind
          that as well;
        - the support of the current line, from the endoflife.date lookup above: `supported until <eolFrom>`,
          `end of life since <eolFrom>`, `supported, no end date set` (`eolFrom` is `null`), or
          `end of life not checked`.
4. **Digest pins.** For `<image>:<tag>@sha256:<digest>`, bump the tag as above and replace the digest with the new
   tag's: `docker run --rm gcr.io/go-containerregistry/crane:<version> digest <image>:<new-tag>` (the index digest of
   a multi-platform image, which is what the pin should hold). An `<image>@sha256:<digest>` without a tag has no
   version to compare: leave it, and list it in the report unless it has a version-source comment that names the
   version.
5. **Update** the outdated pins, and apply the layers' migrations, in-place across all scanned files. **Keep pinned
   pairs in step:** when a pin has a "Keep in step with …" comment (or its partner has one pointing back), set the
   partner to the same release in the same commit, keeping the partner's precision. E.g. the Go template's
   `golangci/golangci-lint:v2.15.0-alpine` image and the `version: v2.15` input of `golangci-lint-action` in
   `ci.yml`, or the `hugomods/hugo` image and `hugo-version` in `docs.yml`. **Checksums move with their version:**
   an `ARG` that verifies a tool's download (e.g. `TERRAMATE_CHECKSUM_AMD64` next to `TERRAMATE_VERSION`) gets the
   checksum of the new release for every architecture, as in "Tools" of the
   [Docker image](references/docker-image.md#tools) layer. When it can't be found, hold the tool back; never drop the
   verification.
6. After updating, rebuild the local Docker images: `task build` (or `task dc:build`) when the Taskfile has one,
   otherwise the Compose equivalent (`docker compose build --pull`) through `code:executing-commands`. A service
   behind a profile whose image or Dockerfile changed (e.g. the Go template's `go-builder`) is rebuilt by name with
   its profile: `docker compose --profile <name> build --pull <service>`. Skip this step when the project has no
   Compose files and no build task.
7. Reset the environment to make sure it is using the latest images: `task reset` when the Taskfile has a `reset`
   task, otherwise the Compose equivalent (`docker compose down`, then `docker compose up -d`) through
   `code:executing-commands`. Skip this step when the project has no long-running Compose services and no `reset`
   task.
8. Run the project checks (as in Phase 3).
9. Check `git status` for all changed files. Stage only files directly related to the image and tool version updates
   (e.g. the Compose files and Dockerfiles found in Phase 0, `.github/workflows/*.yml`, and the Taskfiles when a
   reference was migrated there) and commit. Commit message: `<type>(deps): Updated Docker image versions`. For any
   remaining unrelated changed files, commit them separately with a descriptive message. In a Docker image project,
   the Dockerfiles get one commit per base image or tool instead, with their own checks (the "Update" section of the
   [Docker image](references/docker-image.md#update) layer); this commit then holds the remaining references.
10. If there are no changes, skip the commit step and move on to the next phase.

On failure, isolate this phase (see [Failure handling](#failure-handling)).

## Phase 5 --- GitHub Actions Updates

1. Scan the following files for pinned `uses:` action references:
    - `.github/workflows/*.yml` and `*.yaml`
    - every tracked action file, in any directory: `git ls-files 'action.yml' 'action.yaml' '**/action.yml'
      '**/action.yaml'`. Besides `.github/actions/<name>/`, a repository that publishes its actions keeps them in the
      root or in a directory of their own (e.g. `build-image/action.yml`).

   Leave out the references to this repository itself: they follow
   [References to the repository itself](#references-to-the-repository-itself) below.
2. For each external action (e.g. `actions/checkout@v6`, `golangci/golangci-lint-action@v9`,
   `specsnl/github-actions/build-image@3.1.0`), use the GitHub Releases API of its repository (`<owner>/<repo>`, also
   for an action in a subdirectory) to find the latest release tag. Check every action individually — do not assume
   that a major-version tag (e.g. `@v6`) is already current. A newer major version may exist. Keep the ref's style:
   a major tag stays a major tag (`@v6` → `@v7`), a full version stays a full version, and a commit SHA pin moves to
   the SHA of the new release tag (keeping its `# vX.Y.Z` comment up to date). An action with an `ignore` entry in
   the `github-actions` entry of the Dependabot config follows it, like the images in Phase 4 step 3, and is
   reported with the newer version that is available.
    - **Version Comparison:** Compare the found version with the current version. If the new version is **lower** than
    the current version, use the following concrete fallback:
        - Query the Tags API: `GET https://api.github.com/repos/<owner>/<repo>/tags`. Use the highest
          tag that matches the versioning scheme in use (e.g. `v4`, `v4.2.1`).
        - If you still cannot find a version **equal to or newer** than the current one, record this
          discrepancy in the report and skip updating that action.
3. **Tool versions in action inputs.** Some actions install a tool whose version is pinned in a `with:` input (e.g.
   `version: v2.15` of `golangci-lint-action`, `hugo-version` of a Hugo setup action). Bump such an input to the
   latest stable release of that tool (the action's `action.yml` or README names the tool's repository), keeping its
   precision. Leave alone:
    - ranges and floating values (`~> v2`, `3.x`, `latest`);
    - language runtime versions (`php-version`, `go-version`, `node-version`, `python-version`, …) and
      `*-version-file` inputs: the Go layer moves `go-version` together with `go.mod`, and a PHP or Node version
      change is a project of its own;
    - inputs already bumped with their pinned partner in Phase 4.
4. Update any outdated action versions and tool inputs in-place across all scanned files. When the repository tracks
   `.github/workflows/actions.lock`, re-lock before the commit, also when no version changed: see
   [The workflow lockfile](#the-workflow-lockfile) below.
5. Check `git status` for all changed files. Stage only files directly related to GitHub Actions updates (the
workflows and action files from step 1, and the workflow lockfile) and commit. Commit message:
`<type>(ci): Updated GitHub Actions versions`. For any remaining unrelated changed files, commit them separately
with a descriptive message.
6. If there are no changes, skip the commit step and continue with the runner images below.
7. Scan the same files for `runs-on:` runner labels. Besides plain labels (`runs-on: ubuntu-latest`), also check
labels in arrays (`runs-on: [ubuntu-latest]`) and in `strategy.matrix` values that `runs-on` references through an
expression (e.g. `runs-on: ${{ matrix.os }}`, or `${{ matrix.runner.os }}` for a matrix of objects).
8. Determine the latest **generally available** version of each GitHub-hosted runner image:
    - The authoritative source is the "Available Images" table in the
    [actions/runner-images](https://github.com/actions/runner-images) README
    (`gh api repos/actions/runner-images/readme -H "Accept: application/vnd.github.raw"`). It lists every image
    with its architecture (x64 / arm64) and the YAML labels that select it.
    - Ignore images marked as beta, (public) preview or deprecated — only use stable, generally available labels.
    - Use the architecture column, not the label name, to determine a label's architecture. The naming is not
    consistent across OS families: `ubuntu-26.04-arm` is arm64, but `macos-26` is arm64 and `macos-26-intel` is x64.
9. Update each GitHub-hosted runner label to the latest stable version for its OS family, architecture and size:
    - Replace floating `-latest` labels with an explicit version, even when the `-latest` label already points to
    the newest image (e.g. `ubuntu-latest` → `ubuntu-26.04`, `macos-latest` → `macos-26`,
    `macos-latest-large` → `macos-26-large`).
    - Bump explicitly versioned labels to the latest stable version (e.g. `ubuntu-24.04` → `ubuntu-26.04`).
    - Preserve the architecture, size and variant suffix of the label (e.g. `-arm`, `-intel`, `-large`, `-xlarge`,
    `-vs2026`): `ubuntu-24.04-arm` → `ubuntu-26.04-arm`, `macos-15-intel` → `macos-26-intel`. Arm and other
    variants can lag behind the x64 images, so use the highest version for which that exact variant is generally
    available — never switch a job to a different architecture.
    - Never downgrade: if a label is already on a newer version than the latest stable one (e.g. a beta image),
    leave it as is.
    - Leave self-hosted runners and custom labels (e.g. `self-hosted`, organization-defined larger runner names,
    runner `group:` configurations) untouched.
10. Check `git status` for all changed files. Stage only files directly related to the runner image updates and
commit. Commit message: `<type>(ci): Updated GitHub Actions runner images`.
11. If there are no changes, skip the commit step and continue with the references to the repository itself below.

On failure, isolate this phase (see [Failure handling](#failure-handling)).

### The workflow lockfile

Only for a repository that tracks `.github/workflows/actions.lock`. That file locks the actions of the workflows it
lists, with the actions those use in turn, to a commit
([documentation](https://docs.github.com/en/actions/concepts/security/workflow-dependency-lockfiles)). A changed
`uses:` without a matching entry makes the lockfile invalid, so the workflow and the lockfile always go in the same
commit. Never create a lockfile, add a workflow to it or edit it by hand: adopting it is the project's decision.

1. The **locked workflows** are the paths under the `workflows:` key of the lockfile. Pass them to every command below:
   an error in any other workflow would block the run.
2. The commands need the [`gh-actions-lock`](https://github.com/github/gh-actions-lock) extension of `gh`
   (`gh extension list`). When it is missing, or too old for the lockfile (exit code 2), install the latest one for
   this run only, without touching the user's extensions: set `XDG_DATA_HOME` to a new temporary directory for
   `gh extension install github/gh-actions-lock` and for the commands below.
3. Re-lock from the repository root:
   `gh actions-lock --relock --no-onboard --no-narrow --no-interactive <locked workflows>`.
    - `--relock` also moves a major tag or branch that stayed the same (`@v7`) to its current commit.
    - `--no-onboard` keeps the other workflows out of the lockfile.
    - `--no-narrow` keeps the ref's style; without it, `@v7` can become `@v7.0.1`.
    - Add `--ignore-local-actions` only when the run reports a `local action` error that the lockfile on `<default>`
      has too. Don't rewrite `./` references to `$/`; recommend it in the report.
4. An error means that nothing was written. Restore the ref of each action the errors name and run step 3 again, so the
   other updates still go through. List each restored action, with the error, in the PR body. Never pass
   `--accept-moved`: it trusts a commit that is no longer in the action's history, which a person has to review.
5. Check the result: `gh actions-lock --verify --no-onboard --no-interactive <locked workflows>` (with
   `--ignore-local-actions` when step 3 needed it) has to exit with 0.

When `gh` is missing or not logged in, the extension can't be installed, or the lockfile can't be made valid: restore
the lockfile, the locked workflows and the action files they use, keep the updates of the other files, and list the
held-back updates in the PR body.

Reusable workflows (`jobs.<job_id>.uses`) and container images are not in the lockfile and are updated as usual.

### References to the repository itself

Only for a repository that publishes actions or reusable workflows and calls them by its own tag, e.g. `build.yml` in
`specsnl/github-actions` with `uses: specsnl/github-actions/build-image@3.2.1`. Such a reference has to name the
version that is *about to be* released: when a new tag contains an updated `build-image` but its `build.yml` still
calls the previous tag, the update never reaches the consumers.

1. Find the references with the `<owner>/<repo>` of the `origin` remote:
   `git grep -nIiE 'uses:.*<owner>/<repo>(/[^@[:space:]]+)?@' -- '*.yml' '*.yaml'`. None: skip this section. Local
   references (`uses: ./…`) have no version and need nothing. Leave a branch (`@main`), a major tag (`@v3`) and a
   commit SHA as they are; list a SHA in the report, since the SHA of the next release isn't known yet. Also leave a
   reference to an action in a step of a [locked workflow](#the-workflow-lockfile), or in an action file it uses: the
   next tag doesn't exist yet, so it can't be locked. List it in the report with the recommendation to call the action
   as `$/<path>`, which needs neither a version nor a lockfile entry.
2. Find the latest released version: the highest stable tag in the versioning scheme of the references
   (`gh api repos/<owner>/<repo>/tags --paginate --jq '.[].name'`).
3. Decide whether to bump, from the files this run changed (`git diff --name-only <source>...HEAD`):
    - **A referenced action or workflow changed** (a file in the action's directory, or the reusable workflow
      itself): bump, unless the references already name a version above the latest release. Then an unreleased bump is
      already on `<default>`: keep it, and use that version in the post-merge task.
    - **Only other published workflows or actions changed:** don't bump, but add the post-merge task, because
      consumers only get the change with a new tag.
    - **Neither changed:** skip the rest of this section.
4. Choose the next version by the repository's own release rules when it documents them (e.g. `docs/releasing.md`).
   Without rules it is a **patch** release. When someone can answer (see `code:autonomous-execution`), offer patch
   (recommended) and minor; without an answer, use patch. Never choose a major version: when an update looks breaking
   for the consumers (e.g. an input or output of a published action changed), say so in the PR body.
5. Set every reference from step 1 with a full version, except the ones step 1 leaves, to the next version, all in one
   commit. Also update the examples in the documentation that name the latest released version
   (`git grep -nIiF '<owner>/<repo>' -- '*.md'`, only the ones with `@<latest>`), but not a changelog, a migration
   guide or another text about an older version. Commit message:
   `<type>(ci): Bumped the internal version references to <next>`.
6. Add the post-merge task from [Final State](#final-state) to the PR body. Never create or push the tag: releasing is
   up to a person after the merge. Until the tag exists, the new references on `<default>` don't resolve, so a check
   that runs such a reference fails on the PR; name it in the PR body rather than reverting the bump.

On failure, isolate this section: restore the references and list it in the PR body, with the note that they have to
be bumped before the next release.

## Phase 6 --- Dependabot Coverage

1. Check whether the project has a Dependabot config: `.github/dependabot.yml` or `.github/dependabot.yaml`. If
there is none, skip this phase entirely — do not create one.
2. Inventory every updatable resource tracked in the repository (use `git ls-files`, so `vendor/` and
`node_modules/` are skipped) and map each one to its Dependabot `package-ecosystem` and directory:
    - The manifests of each layer, mapped as its "Dependabot" section says (`composer.json` → `composer`,
    `package.json` → `npm` or `bun`, `go.mod` → `gomod`), in the directory containing the file.
    - Dockerfiles (the same set found in Phase 0, e.g. `php/Dockerfile`, `nginx/Dockerfile`) → `docker`, in the
    directory containing the file.
    - Docker Compose files (the same set found in Phase 0, e.g. `compose.yml`, `compose.*.yml`) →
    `docker-compose`, in the directory containing the file.
    - `.github/workflows/*.yml` → `github-actions`, with directory `/` (Dependabot then scans `.github/workflows`
    itself, and an `action.yml` in the root). Action files in any other directory (`.github/actions/<name>/action.yml`,
    `<name>/action.yml`) are **not** covered by `/` — each directory with an action that has external `uses:`
    references needs its own entry (e.g. `/.github/actions/<name>`, `/<name>`) or a matching glob.

    Leave out a `package.json` or `composer.json` that belongs to a vendored, prebuilt bundle, e.g. a third-party
    editor's custom build committed under `public/`. It is one only when all three hold:
    - there is no lock file next to it;
    - its build output is committed next to it (e.g. `build/`, `dist/`, a tracked `vendor/` or `node_modules/`);
    - nothing in the project builds or loads it: the root `package.json` (scripts, workspaces),
    `pnpm-workspace.yaml`, the root `composer.json` (a `path` repository), the Taskfile, the Dockerfiles and the CI
    workflows don't reference its directory. A glob that matches the directory (e.g. `packages/*`) is a reference.

    Dependabot would only bump the ranges in such a file without rebuilding the committed output, so its PRs would
    change nothing that ships. Don't add coverage for it; list it in the PR body's `## Decisions and skipped steps`
    so a person can decide. This never applies to the project root's own manifests. An existing entry that already
    covers such a directory stays as it is (see step 4).
3. For each resource, check whether an entry under `updates` covers it: the `package-ecosystem` must match, and the
resource's directory must be listed in `directory`, or in `directories` (directly or through a glob such as
`/.github/actions/*`). Report every uncovered resource — for example, a project with `compose.yml` in the root but
no `docker-compose` entry is missing coverage for its Compose images.
4. Add coverage for each uncovered resource:
    - If an entry already exists for that ecosystem, add the missing directory to it. Convert a single `directory`
    key to a `directories` list when needed (e.g. `directory: "/"` → `directories: ["/", "/docker"]`).
    - Otherwise, add a new `updates` entry for the ecosystem. Mirror the conventions of the existing entries
    (`schedule`, `groups`, `labels`, `commit-message`, `open-pull-requests-limit`, `target-branch`, etc.) so the
    new entry behaves like the rest.
    - Do not change settings of existing entries beyond adding directories, and do not remove entries. If an
    entry points to a directory or ecosystem that no longer exists in the project, leave it in place and mention it
    in your final report.
5. Check `git status` for all changed files. Stage only the Dependabot config and commit. Commit message:
`<type>(ci): Updated Dependabot configuration`.
6. If there is no Dependabot config or everything is already covered, skip the commit step and move on to the next
phase.

On failure, isolate this phase (see [Failure handling](#failure-handling)).

## Phase 7 --- Copyright Year

Only for a license file with a copyright year in the repository root (`LICENSE`, `LICENSE.md`, `LICENSE.txt` or
`COPYING`, as tracked by git). Skip this phase when there is none, or when it has no year.

1. Find the copyright line(s) the project owns, e.g. `Copyright (c) 2024 <owner>` or `Copyright 2020-2025 <owner>`.
   Leave lines of third parties alone (a vendored notice, a second copyright holder listed below the project's own).
2. When the last year isn't the current year:
    - a single year becomes the current year (`2024` → `2026`);
    - a range gets the current year as its end (`2020-2025` → `2020-2026`).
3. Commit only the license file. Commit message: `<type>: Updated the copyright year`. No change: skip the commit.

## Phase 8 --- Final Checks

Phase 8 is informational only — findings here do not block the PR. Create the PR first (see Final
State below), then report the Phase 8 summary to the user.

1. Run the "Audit and outdated" section of each layer (security audits and the major updates of the direct
dependencies), create a summary of the results, and suggest to the user to fix the issues and do the major updates
that are found.
2. List the pins Phase 4 couldn't check (no version source, a tag-less digest pin, a lower version found), and the
   pins that were kept on purpose: by a layer (e.g. the runtime line of a Docker image), or by a rule of Phase 4
   step 3 (a stateful service on its major, a Dependabot `ignore` rule, a newer line that is end of life). The
   latter come with the newer versions that are available and the support of the current line, as "Report what was
   held back" describes.
3. Keep this phase a short summary. For a full audit and major-version analysis, point the user to the
`/deps:project-health-check` skill; don't run it from here.

------------------------------------------------------------------------

## Final State

When there are no changes after all update steps, the run ends here with a report instead of a PR: dependencies
are already up to date. The report also lists the skipped phases and decisions, and the results the layers report
without a commit (e.g. the test run of a Composer library without a committed `composer.lock`, and its major version
suggestions). Delete the empty branch (and the worktree, when one was created, after taking its stack down as in
Phase 2) — it has no commits of its own. The open PRs of earlier runs (Phase 1 step 4) stay open, since nothing
replaces them: list them in the report.

- The `vendor-updates` branch holds one commit per step that changed something, in this order (more if unrelated
side-effect changes were committed separately per the Commit Strategy):
    1. The layers' commits from Phase 3, in layer order (e.g. Composer dependencies; Go version, Go modules, Hugo
       modules; `<pm>` version, `<pm>` dependencies)
    2. Docker image versions (in a Docker image project: one commit per base image or tool, then the remaining
       references)
    3. GitHub Actions versions
    4. GitHub Actions runner images
    5. Internal version references (a repository that calls its own actions by tag)
    6. Dependabot configuration
    7. Copyright year
- Branch: `vendor-updates`, or the suffixed name chosen in Phase 1 step 3.
- Based on the chosen source from Phase 1 step 2 (latest `origin/<default>` by default, or local `<default>` if
selected).
- The working tree should be clean.
- **This skill explicitly authorizes invoking the `github:create-pr` skill to push the `vendor-updates`
  branch and open the pull request against `<default>` as the final step.** The `github:create-pr` skill will handle title
  format discovery and branch push. Because the project checks have already run during the update phases,
  you may skip the `github:ci-green-check` step inside `github:create-pr` (treat it as already satisfied).

  Pass the following suggested title and body to the `github:create-pr` skill:

  **Suggested PR title**: `Update dependencies`.

  This is an automated dependency update with **no associated ticket**. Therefore:

  - Do **not** ask the user for a ticket or issue number — none exists for this work.
  - The `github:create-pr` skill verifies the title format against `.github/pr-title-checker-config.json`.
    Apply whichever format it requires:
    - If the format requires a ticket prefix (e.g. `KLIN`, `ABC`): use the placeholder issue
      number `000`, giving `<PREFIX>-000: Update dependencies` (for example `KLIN-000: Update dependencies`).
      Derive `<PREFIX>` from the checker config's allowed pattern, or from the prefix used by
      existing branches/PRs in the repository.
    - If the format requires a conventional-commit prefix instead: use `<type>: Update dependencies` with the
      commit type from Phase 0 step 7 (e.g. `chore: Update dependencies`).
  - In a non-Specs project without a title checker config, follow the title conventions of the repository's recent
    pull requests (and its contributing guide, if any); fall back to `Update dependencies`.

  **Suggested PR body**: Include only the bullets for steps that produced actual changes: each layer's PR body
  bullets (in layer order), followed by the generic ones below. If any additional side-effect commits were made
  (e.g. `docs: Updated AGENTS.md`), add them as extra bullets under `## Summary`.

  ```md
  ## Summary
  - <the layers' bullets, e.g. "Updated Composer dependencies", "Updated Go to 1.27.5", "Updated Go modules",
    "Updated pnpm dependencies">
  - Updated Docker image versions
  - Updated GitHub Actions versions
  - Updated GitHub Actions runner images
  - Bumped the internal version references to <next>
  - Added missing resources to the Dependabot configuration
  - Updated the copyright year

  ## Decisions and skipped steps
  - Skipped the pnpm dependencies (Phase 3): `pnpm run build` failed with <error>
  - Held back `vendor/package` at 1.2.3: the update breaks <check>
  - Kept `postgres` on 17 (a stateful service): 18 and 19 are available, 17 is supported until 2029-11-08
  - Kept `redis` on 8.8 (the Dependabot config ignores its major and minor updates): 8.10 and 8.12 are available,
    8.8 is supported until 2027-01-29
  - Moved `postgres` from `16-bookworm` to `16-trixie`: an existing local volume reports a collation version
    mismatch until its databases are reindexed (`REINDEX DATABASE <name>`, then
    `ALTER DATABASE <name> REFRESH COLLATION VERSION`) or the volume is recreated
  - Kept `owner/action` on v2.1.0 (v3.0.0 is available): `gh actions-lock` can't lock it, <error>
  - Replaces #<n>, which is closed

  ## Test plan
  - [ ] Review the dependency changelog(s) for any breaking changes or notable updates.
  - [ ] Verify the CI workflows pass on the updated runner images.

  ## Post-merge tasks
  - [ ] Create and push the tag `<next>` on the merge commit right away: the internal references don't resolve until
    it exists, and consumers only get these updates with a new tag.
  ```

  Only include the runner images test plan item when the runner images were updated. Only include the
  `## Post-merge tasks` section when Phase 5 asks for it (see
  [References to the repository itself](#references-to-the-repository-itself)), and leave out the part about the
  internal references when they weren't bumped. Only include the
  `## Decisions and skipped steps` section when there is something to list: every skipped or isolated phase or
  step, held-back dependency, image or action kept below the newest version and OS release move (Phase 4 step 3),
  chosen
  source or branch name other than the defaults, replaced PR, worktree Docker decision (Phase 2), cache volume
  ownership change, and skill-gap issue filed.
- **Replace the PRs of earlier runs** found in Phase 1 step 4, once the new PR exists: close each one with a comment
  that links the new PR. Leave its branch in place, since it may hold fixes someone pushed by hand:

    ```bash
    gh pr close <n> --comment "Replaced by #<new>, a fresh dependency update from <default>."
    ```

  When `github:create-pr` didn't open a new PR, close nothing. When closing a PR fails, leave it open and list it in the
  new PR's `## Decisions and skipped steps` (with `github:update-pr`) instead of the "Replaces" bullet.
