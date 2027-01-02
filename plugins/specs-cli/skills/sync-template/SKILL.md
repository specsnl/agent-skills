---
name: sync-template
description: >
  Use this skill to bring a project up to date with the specs CLI template it was scaffolded from
  (specs-go-cli-template, specs-hugo-template, specs-laravel-project-template, specs-laravel-package-template, or any
  other `specs` template), to turn an option of that template on or off later, to carry a rename of the project
  through the template's files, and to add or update the `.specs-template.json` record of the template and its
  values. Triggers include "sync with the template", "update this project to the latest template", "what changed in
  the template since", "add the docs site option to this project", "add the template record", "werk dit project bij
  naar de nieuwste template". Not for dependency updates (`deps:update-project`) and not for scaffolding a new project.
---

# Sync a project with its template

A project is a copy of its template from the day it was scaffolded, plus everything that was built since. Comparing it
with today's template mixes up the two. So render the template **twice** and let git merge the difference:

- **base**: the template at the commit the project is in sync with, with the values the project has now;
- **target**: the template at the new commit, with the values the project should have.

Base → target is exactly what the template changed. Git applies that to the project with a three-way merge, so what the
project changed itself stays, and only places that both changed become a conflict.

The same two renders cover three jobs:

| Job                            | Base                       | Target                     |
|--------------------------------|----------------------------|----------------------------|
| Update to the newest template  | old commit, current values | new commit, current values |
| Turn an option on or off       | same commit, old values    | same commit, new values    |
| Rename the project or its repo | same commit, old names     | same commit, new names     |

Do one job at a time, each in its own commits. Update first when a project needs more than one: an option often changes
files that a project behind on its template doesn't have yet. A rename only reaches the template's files, so search the
project for the old name afterwards.

Follow the `code:autonomous-execution` skill: this skill never stops to ask without a default, and every decision and
skipped part goes into the result. Run project commands through `code:executing-commands`.

## Step 1 — Prepare

1. Work on a new branch in a fresh worktree from `origin/<default>`, e.g. `chore/sync-template`. The merge in step 5
   needs a clean checkout, and the user's own stays untouched.
2. Read `.specs-template.json` ([what it is](references/record.md)). Without one, find the template: a mention in
   `AGENTS.md` or the README, the scaffold commit or its issue (`git log --grep=template -i`), or the layout compared
   with the `specsnl/specs-*-template` repositories.
3. Clone the template into a temporary directory. Don't use the copy in the local `specs` registry, which can be behind.
   The target is its newest commit, or the one that was asked for.

No template fits? Report what was compared and end there.

## Step 2 — Find the base commit

Take the first that exists:

1. `commit` in the record.
2. **The last sync by hand**: a pull request or commit such as "Sync with specs-go-cli-template". The base is the newest
   template commit from before the last commit of that branch, unless the pull request names another one.
3. **The scaffold commit** of the project: the newest template commit from before it. The registry copy it was made with
   can have been older, so render the two or three commits before it too, and take the one with the smallest difference
   from the scaffold commit (`git diff --stat <render> <scaffold commit>`). Differences in table padding, the year and
   lock files come from hooks and dates, and don't count.
4. **None**: the template is younger than the project, or was taken over by hand. Follow
   [Without a base](#without-a-base).

Too old a base repeats changes the project already has, which shows up as conflicts where both sides say nearly the
same. Too new a base silently leaves changes out. When in doubt, take the older one.

## Step 3 — Collect the values

Write two JSON files outside the project, one for the base and one for the target: variable → value, without the rest
of the record. With a record, start from `jq .values .specs-template.json`. Without one, read the variables in
`project.yml` of the base commit and get each value from the project: the module path, image names, the command in the
scaffold issue, and whether the files of an option exist.

Then compare `project.yml` at both commits:

- **A new option:** check whether the project already has the feature, built by hand. When it has, the target value is
  `true`: the default `false` would bring back what that feature replaced. Otherwise keep the default, and list the
  option in the result as available. Don't turn features on that nobody asked for.
- **A renamed or dropped variable:** carry the value over to its successor. The template's commit says what replaced it.
- **A record that contradicts the project** (an option is `false` but its files are there): the project is right.
  Correct both files and say so.

Check the values against the project: `git diff --stat <base render> HEAD` must not show the project's name, repository
or description on nearly every line.

## Step 4 — Read what changed

```bash
git -C <template-clone> log --first-parent --format='%h %s' <base>..<target>
git -C <template-clone> diff <base> <target> -- project.yml README.md
```

The commit and pull request texts explain why something changed, which decides most conflicts. Note what a render
doesn't show: changed hooks, a new secret, a ruleset that has to be imported, a new tool.

## Step 5 — Render and merge

[`scripts/commit-render.sh`](scripts/commit-render.sh), in the directory of this skill, renders a template commit and
stores the result as a commit in the project, without touching a branch. Run it in the project's worktree:

```bash
BASE=$(<skill>/scripts/commit-render.sh . <template-clone> <base> <base-values.json> <tmp>/base)
TARGET=$(<skill>/scripts/commit-render.sh . <template-clone> <target> <target-values.json> <tmp>/target "$BASE")

git diff --stat "$BASE" "$TARGET"       # everything the template changed
git cherry-pick --no-commit "$TARGET"   # merge it into the project
git status --short
```

- It renders with `--no-hooks`, so nothing from the template is executed. Step 7 makes up for that.
- **An old commit no longer renders:** the newer CLI is stricter than the one of that time. Fix the cause in a copy of
  the clone. When that isn't clear, take the first later commit that renders as the base, and compare the commits in
  between by hand.
- **`specs use <owner>/<repo>:<commit>`** doesn't work for a commit id, only for a branch or tag. That is why the script
  renders from a clone.
- **Start over** with `git reset --hard`, only in the fresh worktree of step 1.

## Step 6 — Resolve

Go through every conflict, and through every file that merged cleanly too: a clean merge can still be wrong for this
project.

| Situation                                                                          | What to keep                                                                                                                                    |
|------------------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------|
| Both raised a version                                                              | The newest one. When the template is behind, the project's                                                                                      |
| The project deliberately does it differently, with a reason                        | The project's. Take over the rest of the template's change around it, and record the difference                                                 |
| The project differs, and nothing says why                                          | The template's for shared tooling (Taskfiles, Compose, CI, linters), the project's for everything about the product (README, docs, source code) |
| The project built the same thing itself                                            | One of the two, never both. Prefer the template's when it does the same, because later syncs then merge cleanly                                 |
| The template deleted a file the project changed                                    | Find where its content went (`git -C <template-clone> log -- <path>`), move the project's part there, then delete it                            |
| The template changed a file the project deleted                                    | Keep it deleted: git left the template's version in the checkout, so `git rm` it                                                                |
| The template adds a file, and the project has it elsewhere                         | Apply the change to the project's own file                                                                                                      |
| Example code (a sample command, test or page)                                      | Skip it when the project has real ones. Take over a change in the pattern itself                                                                |
| The record, or a generated file (`go.sum`, lock files, `*.golden`, `actions.lock`) | Don't merge it. Step 7 writes it again                                                                                                          |

Git marks a deletion as `UD` or `DU` in `git status`, without conflict markers in the file. Search for
`^(<<<<<<<|>>>>>>>)` in the changed files before going on.

Unsure about a choice with a visible effect (a new required check, a release that needs a new secret, a major version)?
Ask when someone can answer. By default, take it over when it works without action from a person, and otherwise leave it
out and list it.

## Step 7 — Finish and check

1. Read the `post-use` hooks in the target's `project.yml`. Run the ones that still make sense in an existing project
   (aligning tables, `task actions:lock`), never the ones for a new one (`git init`, `git add .`).
2. Generate the lock and golden files again with the project's own tasks.
3. Update the record, or add it when there is none: the full id of the target commit and the target values, for
   **every** variable in `project.yml` ([format](references/record.md)). Add its line to `AGENTS.md` when that is
   missing.
4. Run all checks with `github:ci-green-check` (without it: `task checkall`, or the project's own).
5. Look at what is left: `git diff "$TARGET" -- <the files the template changed>`. Every difference is either the
   project's own or a decision to record. Anything else was missed.

A failing check: fix it in the part that causes it. When that doesn't work, take that part of the template's change out
again, keep the rest, and record it.

## Step 8 — Commit

Commit per subject instead of one large "sync" commit, with `github:create-commit`: the tasks and tool services, the
workflows, the release, the code, the docs. The record goes into the last commit, because only then is it true. Work
found along the way that isn't from the template, such as a bug the new checks caught, gets a commit of its own.

Stop there. Open a pull request only when it was asked for, with `github:create-pr`. Remove the temporary clone and
renders; git cleans up the two render commits by itself.

## Without a base

There is nothing to merge, so compare instead. Render only the target and go through its files:

- **Missing in the project:** add it when it is tooling the project lacks, skip example code.
- **Different:** take over the tooling the project has in an older or its own form. Leave source code, README and docs
  alone, apart from a pattern the template's `AGENTS.md` requires.
- **Only in the project:** leave it.

Then write the record with the target commit, also when parts were left out on purpose. From then on every sync has a
base. List the parts that were left out in the result, because a later sync won't bring them up again.

## Result

- The template, and the commits it went from and to (with a compare link), or the values that changed.
- What changed, per subject.
- `## Decisions and skipped steps`: how the base and the values were found when there was no record, where the project
  deliberately differs, what was left out, and options that are available but off.
- What a person has to do: import rulesets, add secrets, change settings.
- Something that belongs in the template itself, such as a bug in it or an improvement the project made: offer to write
  an issue for the template. By default, only list it.
