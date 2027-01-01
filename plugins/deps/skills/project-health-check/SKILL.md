---
name: project-health-check
description: >
    Analyse the dependency health of a project without changing it: security audits, available minor and patch
    updates, a deep analysis of major upgrades (version path, usage, blockers, replacements) and dependency
    reduction, for every ecosystem the project has (Composer, Go modules, Node packages). Writes a Markdown report.
    Use when asked for a health check, a dependency audit or an upgrade analysis, e.g. "/project-health-check",
    "how healthy are the dependencies", "what would a major upgrade take", "welke dependencies kunnen weg".
---

# Goal

Give a complete picture of a project's dependencies — what is vulnerable, what is outdated, what a major upgrade
would take, and which dependencies can go — **without changing the project**. It is the deep dive behind the short
audit overview at the end of `/deps:update-project` (its "Final Checks" phase). The two stay separate: this skill
never runs an update, and `update-project` never repeats this analysis.

Every phase covers **every** ecosystem the project has. What differs per ecosystem lives in a **layer** file next to
this one:

| Layer                              | Detected by                                      | Covers                                        |
|------------------------------------|--------------------------------------------------|-----------------------------------------------|
| [Composer](references/composer.md) | a tracked `composer.json`                        | the Composer packages, PHP and its framework  |
| [Go](references/go.md)             | a tracked `go.mod` (not a Hugo module)           | the Go modules and Go itself                  |
| [Node](references/node.md)         | a tracked `package.json` (not a vendored bundle) | the Node packages, Node and its build tooling |

Read the layer file of every ecosystem the project has. Each one fills in the same parts, in the order of the phases
below: manifests, platform, lock file sync, install, security audit, minor and patch updates, major candidates, usage
footprint, compatibility, blockers, language and framework majors, reduction tools and end-of-life products.

## Ground rules

- **Read-only.** No branch, no commits, and no edits to the manifests and lock files of any layer. Never run a
  command that adds, updates or removes a dependency in the project, except for the dry-runs the layers name. The
  report file is the only file this skill writes.
- **Installing from the lock files is allowed** (`vendor/`, `node_modules/`, the Go module cache): it only restores
  the locked state. See the layers for a project without a lock file.
- **Guard the manifests.** Before Phase 0, copy the manifests and lock files every layer lists to a scratch
  directory outside the project (`mktemp -d`). After every command that resolves dependencies, compare them with the
  copies. If one changed, restore it from the copy (which holds the user's uncommitted edits too) and record which
  command changed it.
- **Commands.** Invoke the `code:executing-commands` skill (with the reference of each stack the project has) before
  running any project command, and run every command through its tiers: a project task first, then the containers,
  the host only as a last resort. The analysis tools of Phase 4 run through the docker tiers too, without being added
  to the project. When the `code` plugin isn't installed, use the same order (a task, the Taskfile's
  `dc:run:<service>` wrapper, `docker compose run --rm`, a pinned `docker run`, the host) and recommend installing it.
- **Never dead-end.** Follow the `code:autonomous-execution` skill. A check that can't run (no network, missing
  credentials for a private repository, a tool that fails) is skipped: continue with the rest, and list it — with the
  error — under "Decisions and skipped checks" in the report. A situation this skill doesn't describe is handled the
  same way, plus a skill-gap issue.

## Phase 0 --- Preparation

A clean working tree is not required: nothing is committed.

1. **Project detection.** Run the "Project Detection" phase of the `deps:update-project` skill
   (`../update-project/SKILL.md`) for the ecosystems, the Specs project check and the Taskfile, with the "Detect"
   section of each of its layers: Specs project or not, framework, application or library, `<pm>`, modules, and the
   Taskfile. Leave out what only matters for an update (the commit type, the default branch).
2. **Lock file sync.** Warn when a lock file is out of sync with its manifest (each layer says how to tell), and
   continue with the lock file as it is.
3. **Installed dependencies.** Install from the lock files where a layer needs it, as its "Install" section says.
   When that fails, compare against the registry instead (see Phase 2) and record it.
4. **Record the platform:** each layer's language and runtime versions (the pinned version and the one the commands
   run in, noting when they disagree), and the main frameworks and build tools with their locked versions.

Summarize these findings in the conversation and continue; don't wait for a reply.

## Phase 1 --- Security Audits

1. Run each layer's security audit.
2. Summarize the findings **by severity**. For each one, record:
    - the package, the advisory (ID and title) and the affected range,
    - whether it is a **direct** or a **transitive** dependency (each layer's "why" command), and through which
      direct dependency it comes in,
    - whether a fixed version exists **inside the current constraints** (each layer says what that means for it). If
      it does, the fix is "run `/deps:update-project`". If not, the fix is a constraint change or a major upgrade:
      add the package (or the direct dependency that pins it) to the Phase 3 candidates with the "security" priority.

## Phase 2 --- Minor and Patch Updates

List what is available within the current major, with each layer's command. The recommendation for all of them is
the same — "run `/deps:update-project`" — so there is no per-package analysis here. Note the packages whose
constraint keeps them from the newer version, because `update-project` won't pick those up.

## Phase 3 --- Major Updates

This is the deep analysis. It reads code and changelogs, so it is the slow part of the run.

### Collect the candidates

- Each layer's major candidates: the direct dependencies whose latest version is a new major.
- Add the candidates Phase 1 found (a vulnerability without a fix inside the current constraints).

### Select (soft limit: 10 per run)

Analyse at most **10 major version bumps per run**, counted across all layers together. A few over the limit is
fine: with 11 or 12 candidates, analyse them all. With many more, select the 10 most important:

1. security-related (Phase 1),
2. packages that block other upgrades (a quick check with the layer's compatibility commands is enough to rank them),
3. by usage footprint (the number of files that use the package).

A group (see below) counts as **one** bump only when its packages really must move together.

Only when someone can answer (see `code:autonomous-execution`), show the full candidate list and ask which packages
or groups to analyse, with this selection as the recommended option. Without an answer, use the selection. The report
lists every candidate that wasn't analysed under "Not analysed" — current → latest, and the number of majors in
between — so a follow-up run can pick them up.

### Group related majors

Suggest upgrading related packages together:

- packages of the same family that release together (each layer gives examples),
- packages that block each other (found in step 3 below),
- packages that need the same language or runtime version bump.

Order the groups so that each one unblocks the next (e.g. the PHP, Go or Node bump first, then the group that needed
it).

### Analyse each package or group

1. **Version path.** List every major between the current and the latest version (e.g. `2.x → 3.x → 4.x`). For each
   hop, read the upgrade guide (`UPGRADE*.md`), the CHANGELOG or the GitHub release notes (`gh release view` /
   `gh api repos/<owner>/<repo>/releases`; each layer says where to find the source repository). Decide whether the
   hops must be **phased** — e.g. major N introduces a deprecation layer that N+1 removes, so the code has to move off
   the deprecated API while still on N — or whether a direct jump is safe. Propose the phases with a rough effort
   estimate per hop (small: config or a few call sites; medium: a codemod plus manual fixes; large: an API redesign
   across many files).
2. **Usage footprint.** Search the tracked code (`git ls-files`, so `vendor/` and `node_modules/` are skipped) for
   what the layer lists. Count the files and call sites. Map the documented breaking changes to the call sites they
   actually affect, and note the ones that don't affect this project. Note where a codemod exists for the jump (each
   layer names its codemod tools).
3. **Compatibility with the rest of the tree,** with the layer's commands: the packages that block the target, the
   language or runtime version the target needs, and a resolution that writes nothing to the project.
4. **Each blocker.**
    - Does a newer release of the blocker support the target? Then it moves along: record it as part of the phase or
      group.
    - If not, is the blocker abandoned or unmaintained? Check the layer's abandonment or deprecation signal, the date
      of the last release, and whether there is an open issue or PR for support of the target. **Suggest a maintained
      replacement**: the one named in the abandonment or deprecation notice first, then a framework or standard
      library built-in, then a well-maintained alternative.
    - If there is no replacement, **measure its usage** (as in step 2) and assess whether it can be dropped or inlined.
5. **Recommendation** per package or group, with the reason:
    - **upgrade** — with the phased path,
    - **upgrade after the blockers** — naming them,
    - **replace** — with the suggested replacement,
    - **drop** — when it is unused or easily inlined,
    - **hold** — e.g. the target needs a language version the project can't move to yet.

### Language and framework majors

Don't analyse the language itself (PHP, Go, Node) or the main framework in depth here. Record the current and latest
versions and the number of majors in between, then hand off as the layer says. Packages that only block because of
the framework or language version join that hand-off ("moves with the Laravel upgrade").

## Phase 4 --- Dependency Reduction

Fewer dependencies is better: dropping a dependency is always a valid option. Check at least the blockers and the
abandoned or deprecated packages from Phases 1 and 3; check every direct dependency when the run has the time. For
each, report:

- its **usage footprint** (as in Phase 3, step 2),
- whether it is **unused** (zero references). Optionally confirm this with the layer's tool, run through the docker
  tiers of `code:executing-commands` without adding it to the project. Tools miss dynamic usage (config strings,
  container bindings, templates, CLI scripts, reflection): confirm each "unused" result with a search before
  reporting it.
- whether it **duplicates a built-in** of the framework, the language's standard library or the platform (each layer
  gives examples).

## Phase 5 --- Other Observations

Cheap extra checks. Each one is optional: skip it when it can't run, and say so.

- **End-of-life status** of each layer's language, runtime and framework, from the endoflife.date API (the source
  the `docker:php-images` skill uses): `https://endoflife.date/api/v1/products/<product>/`, with the products each
  layer names. Report the active-support and security-support end dates of the versions in use. Include the
  stateful service images the project pins (databases, caches, queues, search engines, e.g. in a Compose file) with
  their newer majors: `deps:update-project` keeps those on their major, so a new major only shows up here.
- **Abandoned and deprecated packages** that weren't covered in Phase 3 or 4.
- **Staleness.** Report, without changing anything, what `deps:update-project` would bump: the language and package
  manager versions (the layers' version steps), OpenTofu and Terraform providers, Docker images and pinned tool
  versions (its "Docker Images and Pinned Tool Versions" phase), and GitHub Actions and runner images (its "GitHub
  Actions Updates" phase). Use the detection and version rules of those phases in `../update-project/SKILL.md`; don't
  duplicate them here.
- **Workflow lockfile:** only when the repository tracks `.github/workflows/actions.lock` and `gh extension list` shows
  `gh-actions-lock` (don't install it; skip the check without it). Run
  `gh actions-lock --verify --no-onboard --no-interactive <paths>`, with the workflows under the `workflows:` key of the
  lockfile, which writes nothing. Report what it finds, and the workflows that aren't in the lockfile.
- **Dependabot coverage gaps:** the inventory of the "Dependabot Coverage" phase of `deps:update-project`, steps 2
  and 3, reported only. List the vendored, prebuilt bundles step 2 leaves out separately, not as gaps.

## Report

Write the report to `.ai/reports/project-health-check-<YYYY-MM-DD>.md` in the project root (add `-2`, `-3`, … when
the file already exists), **and** summarize it in the conversation. Don't commit the file; tell the user its path.
When `.ai/` isn't ignored by git, mention that too (adding it to `.gitignore` is up to the user).

Sections in priority order, each split per layer (**Composer**, **Go**, **Node**; leave out the layers the project
doesn't have):

```md
# Project health check — <project> — <YYYY-MM-DD>

<the platform line of each layer, e.g. "PHP 8.4 (runtime 8.4.12), Laravel 12.3, Node 24, pnpm 10.18" or
"Go 1.27.4 (image golang:1.27.4-trixie)">

## 1. Security
### Composer
| Severity | Package | Advisory | Direct / via | Fixed within constraints | Fix |
### Go
### Node

## 2. Major upgrades
### Suggested groups and order
1. <group>: <packages> — <why together> — unblocks <next group>
### Composer
#### <package> <current> → <latest>
- Path: 2.x → 3.x → 4.x (phased: …), effort per hop
- Usage: <files> files, <call sites> call sites; affected breaking changes: …; codemods: …
- Blockers: … (moves along / abandoned → replace with … / no replacement, usage …)
- Recommendation: upgrade / upgrade after blockers / replace / drop / hold — <reason>
### Go
### Node
### Language and framework
### Not analysed
| Package | Current | Latest | Majors skipped |

## 3. Drop / replace candidates
### Composer
### Go
### Node

## 4. Minor and patch updates (→ `/deps:update-project`)
### Composer
### Go
### Node

## 5. Other observations
EOL status, abandoned packages, staleness, workflow lockfile, Dependabot coverage, lock file sync, platform mismatches.

## Decisions and skipped checks

## Suggested next steps
- Run `/deps:update-project` for the security fixes within constraints and the minor/patch updates.
- One suggested issue per upgrade group: title, scope, phased path, effort.
```

Leave out an empty section's table and write "Nothing found" instead. End with the "Suggested next steps": one
suggested issue per upgrade group (title, scope, phased path and effort). Only create those issues on GitHub or
Linear when the user asks for it.

## Final State

- The project is unchanged: no branch, no commits, and every manifest and lock file is identical to the copies made
  at the start (`vendor/`, `node_modules/` and the Go module cache may have been filled from the lock files). A lock
  file this run created (see the layers) is deleted.
- The scratch directories are removed.
- The report file exists at the path given to the user, and the conversation has a summary of it: the security
  findings, the upgrade groups in their order, the drop/replace candidates, the skipped checks and the suggested next
  steps.
