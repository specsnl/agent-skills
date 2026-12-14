---
name: linear-complete-milestone
description: >
  Use this skill whenever the user wants a whole Linear milestone executed end-to-end rather than a single issue.
  Triggers include: "complete milestone M6", "werk deze milestone af", "implement all issues in this milestone",
  "promote the milestone branch to main", or pointing at a milestone base branch and asking to finish the remaining
  feature issues. It covers the full loop per feature issue (branch, implement, local checks, PR, merge, mark Done),
  writing the `docs/m{X}-evaluation.md` milestone evaluation, and promoting the milestone base branch to `main`. Do
  not use this skill for a single issue — use `github:implement-issue` for that — or for opening a PR on its own,
  which is the `github:create-pr` skill.
---

# Linear Complete Milestone

Execute all feature issues of a Linear milestone end-to-end: implement each issue on its own branch, write the
evaluation doc, promote the milestone base branch to `main`, and mark all Linear issues Done.

Follow the `code:autonomous-execution` skill: never stop to ask, take the default written next to each situation and
record every decision and skipped step in the final report.

## Before starting

Read the documentation in `docs/` in full, when the repository has it, before doing anything else. It contains the
architectural decisions, naming conventions and scope boundaries that govern every milestone. Read the project's
CLAUDE.md as well.

## Inputs

Take each input from the user's request; otherwise use the default.

| Input          | Example                               | Default                                                                                                      |
|----------------|---------------------------------------|--------------------------------------------------------------------------------------------------------------|
| Milestone      | `M6 · Settings, Activity Log & Audit` | The earliest milestone of the project that still has open issues                                             |
| Base branch    | `feature/<project>-milestone-<id>`    | The current branch when it isn't the default branch; else the branch named in the milestone or its issues    |
| Linear project | `<Project> - Rebuild v2`              | The project the repository's recent issues and branches belong to (issue keys in `git log` and branch names) |
| Linear team    | `Team <Client>`                       | The team of that project                                                                                     |

When the milestone or the base branch can't be determined, nothing can run: report what is missing and which
candidates were found, and end.

Linear is read and updated through the Linear MCP. When it isn't available, report that the skill needs it and end
without changing anything.

## Steps

### 1 — Read the milestone

1. Fetch all issues of the milestone from Linear.
2. Separate them into:
   - **Feature issues** — the substantive work items, in the order Linear lists them (respect "blocked by"
     relations: implement a blocker first).
   - **Evaluation issue** — titled `MX · Milestone evaluation`.
   - **Promote-to-main issue** — titled `MX · Promote milestone branch to main`.
3. Skip feature issues that are already Done (their PR is merged) and record them.
4. Pull and check out the base branch locally before starting.

`<KEY>` below is the team's issue key (the prefix of the issue identifiers, e.g. `ABC` in `ABC-123`) and `X` the
milestone number from its name. When the milestone name has no `MX` prefix, use a short slug of the name instead.

### 2 — Implement each feature issue

Repeat for every feature issue:

1. Create a branch from the base branch, named like the project's existing feature branches (e.g.
   `feature/<key>-{N}-{slug}` in lowercase); without a convention, use Linear's branch name for the issue.
2. Read the issue description and acceptance criteria carefully.
3. Implement following all project conventions (CLAUDE.md, `docs/`).
4. Run the local checks with the `github:ci-green-check` skill: all tests pass, no new static analysis errors, no
   style violations.
5. Commit with the `github:create-commit` skill: `<KEY>-{N}: {title}`.
6. Invoke the `github:create-pr` skill to push and open a PR targeting the base branch.
7. Monitor CI — fix any failures and push corrections.
8. Squash-merge the PR once all checks are green. When the repository's rulesets don't allow squash merges, use the
   method they require and record it.
9. Mark the Linear issue **Done**.

When an issue can't be finished (checks stay red after the fix loop, the requirement is unclear in a way the docs
don't resolve): leave its PR open (a draft when checks fail), don't merge it and don't mark it Done. Record the
reason and continue with the next feature issue that doesn't depend on it.

### 3 — Write the milestone evaluation

1. Pull the updated base branch.
2. Create a branch for the evaluation issue, named like the feature branches (e.g.
   `feature/<key>-{eval-N}-m{X}-evaluation`).
3. Write `docs/m{X}-evaluation.md` with these sections:
   - **Issues table** — issue ID, title, PR number, status
   - **What was built** — one subsection per feature issue covering key files, decisions, and any defects caught
     during CI
   - **Code quality assessment** — consistency with codebase conventions, test coverage table, static analysis
     findings fixed
   - **Deviations from plan** — table of deviation / reason / impact (including the issues that couldn't be
     finished)
   - **Follow-up for future milestones** — concrete items with milestone references
4. Lint the markdown: the project's markdown task (e.g. `task md:checkstyle`), else `markdownlint-cli2` on the file,
   run as the `code:executing-commands` skill describes.
5. Commit, then invoke the `github:create-pr` skill to push and open a PR targeting the base branch. Merge once CI
   passes.
6. Mark the evaluation Linear issue **Done**.

Without an evaluation issue, still write the evaluation and record that no issue was marked.

### 4 — Promote the milestone branch to main

Only when every feature issue of the milestone is merged and the evaluation is merged. Otherwise skip this step,
leave the base branch in place and list what is still open in the report.

1. Invoke the `github:create-pr` skill to open a PR from the base branch → `main`.
2. Confirm all CI checks pass.
3. Squash-merge (or the method the rulesets require).
4. Delete the base branch.
5. Mark the promote-to-main Linear issue **Done**.

## Conventions

- One PR per Linear issue — never bundle unrelated issues in a single PR.
- Squash-merge feature PRs into the milestone base branch, and the milestone base branch into `main`, unless the
  rulesets require another method.
- The evaluation doc structure must match the existing `docs/m*-evaluation.md` files in the repo.
- Linear issues are marked Done only after their corresponding PR is merged, not before.
- A new model comes with tests, and with a factory when the framework has them (e.g. Laravel).

## Report

- The feature issues with their PR and status (merged, open with the reason, skipped as already Done).
- The evaluation PR and whether the milestone was promoted to `main`.
- Decisions and skipped steps.
