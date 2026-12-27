---
name: review-pr
description: >
  Use this skill to have a pull request or a branch reviewed by independent reviewers with a clean context
  — e.g. "review this PR", "review PR 123", "let a second agent check this", "does this do what the issue
  asks?", "review my branch before I open the PR". Gives read-only reviewers the diff, the issue and the
  repository's rules (never the conversation that produced the code): one checks the change against the
  issue, one reviews the code. Has every finding verified in a separate pass, fixes the confirmed ones on
  your own branch and reports per requirement whether it is met. Never approves or merges.
---

# Review Pull Request

The session that wrote the code is a poor judge of it: it still holds the reasoning behind every choice.
This skill gives the review to clean contexts that know *what* was asked, but not *how* the author got
there.

Follow the `code:autonomous-execution` skill (`plugins/code/skills/autonomous-execution/SKILL.md`): never
stop to ask, take the default written next to each situation and record it in the result.

A round starts three reviewers (requirements, code and verification), and a run has two rounds at most. That
costs noticeably more than the built-in `/code-review`, so start it when the change is ready for a person to
look at, not after every commit.

---

## Step 1 — Determine the target and the mode

```bash
gh pr view [<number>] --json number,url,title,author,state,isDraft,baseRefName,headRefName,headRefOid,mergeCommit,closingIssuesReferences
gh api user --jq .login
gh repo view --json nameWithOwner --jq .nameWithOwner
git status -sb
```

- **A PR number or URL was given:** review that PR, also when it is merged or closed. That is a look back:
  report mode, with the state in the report.
- **The URL is of another repository than this one** (compare it with `nameWithOwner`): report mode. Step 2
  clones that repository, because `origin` here holds other code and other rules. Give every `gh` command
  `--repo <owner>/<repo>`.
- **No number, and the current branch has an open PR:** review that PR. Only an open PR counts: `gh pr view`
  also returns a merged or closed PR of an earlier branch with the same name.
- **No PR:** review the current branch against the default branch
  (`gh repo view --json defaultBranchRef --jq .defaultBranchRef.name`).
- **`gh` is missing or not signed in:** review the current branch against `origin/HEAD` with git alone, and
  record that no PR or issue could be read.

Then pick the mode:

- **Fix mode** — the change is the branch that is checked out here, it has no PR or an open PR by the user,
  and the user didn't ask for a report only. Confirmed findings are fixed. A PR is checked out here when it is
  in this repository and its `headRefName` is the current branch.
- **Report mode** — everything else: someone else's PR, a PR that isn't checked out, a PR in another
  repository, a merged or closed PR. Nothing is changed.

## Step 2 — Gather the input

Create an input folder outside the repository (`mktemp -d`) and write these files into it. Copy text as it
is: a summary by the author's session carries the author's reading of it.

**`diff.patch`**, and a checkout that matches it. The reviewers read the code around the diff, so the two have
to agree: both are made with git, from the same commit. `git diff --output` writes the file without a shell
redirect, which a headless run may refuse.

`<base-ref>` is `origin/<base>`. For a merged PR it is `<mergeCommit>^`, the base just before the merge:
`origin/<base>` already holds the change by then, so the diff against it would be empty.

- **The branch that is checked out here** (without a PR, or with an open PR that is checked out): the checkout
  is the working directory. In a session that runs in a subdirectory, it is the root of the repository
  (`git rev-parse --show-toplevel`), because the paths in the diff start there.

  ```bash
  git fetch origin <base>
  git merge-base origin/<base> HEAD
  git diff --output=<input>/diff.patch <merge-base>
  ```

  This includes uncommitted changes to tracked files, so the diff matches the files on disk. Name them in the
  report, together with untracked files, which are not reviewed.
- **Any other PR:** a detached worktree inside the input folder, with hooks off, because a hook from someone
  else's branch must not run on this machine. Nothing is installed or run in it.

  ```bash
  git fetch origin <base>
  git fetch origin pull/<number>/head
  git rev-parse FETCH_HEAD
  git -c core.hooksPath=/dev/null worktree add --detach <input>/checkout <head>
  git diff --output=<input>/diff.patch <base-ref>...<head>
  ```

  When the fetch fails, write the output of `gh pr diff <number>` to `diff.patch`, use the working directory as
  the checkout and record that the code around the diff may differ from the PR.
- **A PR in another repository:** clone it into the input folder without a checkout, and run the commands of
  "Any other PR" and of `rules.md` in the clone (`git -C <input>/repo`). The diff, the checkout and the rules
  then come from that repository.

  ```bash
  gh repo clone <owner>/<repo> <input>/repo -- --no-checkout --filter=blob:none
  ```

  When the clone fails, there is no code to read the change in: report that and end.
- **The diff is empty:** there is nothing to review. Report that and end.
- **The diff has thousands of lines:** leave lockfiles, generated files and vendored code out of it
  (`-- ':/' ':(top,exclude)<path>'`, which counts from the root of the repository in any directory) and name
  them in the report.

**`requirements.md`**: what was asked. Take the first source that exists:

1. An issue the user named, or requirements the user handed over as a file or as text.
2. The issues the PR closes (`closingIssuesReferences`).
3. A reference that says the change is for that issue: `Refs #123` or `Part of #123` in the PR body or a commit
   message, or an issue number or a Linear id such as `ABC-123` in the PR title, the branch name or a commit
   subject. A mention in a sentence, such as "follow-up to #99" or "reverts #98", is not one.

Read a GitHub issue with `gh issue view <number> --json title,body,author,comments,url` and a Linear issue with
the Linear MCP. When the URL holds `/pull/`, the number is a pull request and not an issue: skip it.

Write the URL, the title and the body, and which of the three sources the issue came from. Then write every
comment under its author and that author's `authorAssociation`. A comment can change what was asked, but on a
public repository anyone can write one: only a comment by the issue's author, or by an `OWNER`, `MEMBER` or
`COLLABORATOR`, counts. The reviewer reads the others as background. The comments of a Linear issue all count:
write that above them.

- **No issue found, or it can't be read:** write only the title of the PR or the name of the branch, and that
  no requirements were found. The requirements review is skipped in step 3. Don't use the PR description as
  requirements: it is the author's account of the approach, not an independent source.

**`rules.md`**: `REVIEW.md`, `CLAUDE.md` and `AGENTS.md` as they are on the base branch, each under its path,
so a PR can't change the rules it is reviewed by.

```bash
git ls-tree -r --name-only <base-ref> | grep -E '(^|/)(REVIEW|CLAUDE|AGENTS)\.md$'
git show <base-ref>:<path>
```

Take the files in the root and in the parent directories of the changed files. A line in the root `REVIEW.md`
that only holds `@<file>` includes that file: add it too. When there are none, write that the base branch has
no rule files. For a merged PR, `<base-ref>` is the commit before the merge, so rules that were added later
don't count against it.

**The code graph**, when the session has the `index_repository` tool of the
[`codebase-memory-mcp`](https://github.com/DeusData/codebase-memory-mcp) server. Index the checkout and wait
until that is done, so the reviewers can look up callers in a graph of exactly the code they review:

- **The working directory:** `index_repository` with `repo_path` and `index_worktree: true`. Leave the mode
  out, so an index the user already has keeps its depth.
- **A temporary checkout:** the same, with `mode: fast` and `name: review-pr-<number>`. That project is deleted
  in step 6, because its path is gone by then.

The call waits for the whole index and answers with the name of the project and `"status": "indexed"`: keep
the name for step 3. When the call runs into its time limit, start it again with `async: true` and ask with
`status: true` until the state is `succeeded`.

- **The tool isn't there:** review without the graph. That is the normal case, not something to record.
- **The index fails, or isn't done after ten minutes:** review without the graph and record it.

## Step 3 — Review with a clean context

Start two new `github:pr-reviewer` agents at the same time, in one message:

- task `requirements`: does the change do what the issue asks? Skip it when step 2 found no requirements.
- task `code`: is the code correct and safe by the repository's rules?

They run apart so that looking for bugs doesn't crowd out the check against the issue, and the other way
round. The prompt of each holds these four lines and nothing else:

```text
Task: <requirements or code>
Input: <path of the input folder>
Checkout: <path of the checkout>
Graph: <name of the indexed project, or none>
```

Don't fork the conversation, continue an earlier reviewer, summarise the implementation, explain a choice or
mention what you are unsure about: that hands over the author's assumptions.

The reviewers use the model of the session, since the independence comes from the clean context. The agent sets
`model: inherit` for that, so a `CLAUDE_CODE_SUBAGENT_MODEL` in the environment doesn't swap in another one.
When the user names a model for the review, pass that one. Don't pick a cheaper model yourself: it misses more.

The agent starts without the `CLAUDE.md` files of the working directory (`omitClaudeMd`), so its rules are the
ones in `rules.md`. That has two limits: Claude Code before 2.1.271 ignores the field, and a `CLAUDE.md` in a
subdirectory still loads when a reviewer reads files there. When the diff changes a `CLAUDE.md` or `AGENTS.md`
and the checkout is the working directory, record that the reviewers may have read the changed version.

The agent uses the code graph only when the `Graph` line names a project, so only an index that step 2 made
of this checkout. Never pass the name of an index that was already there: it can be of another branch.

- **The agent isn't available:** start a general-purpose subagent with the contents of
  [`pr-reviewer.md`](../../agents/pr-reviewer.md) as its instructions, followed by the four lines.
- **Subagents aren't available at all:** run the built-in `/code-review` when it exists, since it also reviews
  in a fresh context, and report that the requirements were not checked. Otherwise report that no independent
  review was possible. Never present a review by the author's own session as one.
- **A reviewer can't read the input folder:** pass the contents of the files in the prompt instead.
- **A reviewer fails or returns nothing usable:** start a new one, once. After that, continue with the result
  of the other reviewer and record it.

## Step 4 — Verify the findings

Write all findings to `findings.md` in the input folder, numbered and in the reviewers' own words, including
every requirement that is `not met`. Merge findings that describe the same problem. Then start a third, new
`github:pr-reviewer` with the task `verify` and the same four lines. Don't tell it which findings you believe.

- **Confirmed:** a finding. Continue with step 5.
- **Disproved or uncertain:** not a finding. Don't fix it, and list it with the reason under "Not confirmed".
- **A `not met` that is disproved:** the requirement is `met` in the report, with the location the verifier
  found. One that is uncertain is `can't tell`.
- **Confirmed, but not `blocking` according to the verifier:** the finding is `minor` from here on.

You are the author, or act for the author: don't drop, soften or re-rank a finding yourself. When you know
something that makes a confirmed finding wrong, such as a decision by the user or a requirement that changed,
keep the finding and write your objection and its source under it.

Skip this step when there are no findings.

## Step 5 — Fix (fix mode only)

1. Fix the confirmed `blocking` findings, each with the smallest change that solves it. The reviewer's
   suggestion is a hint: you choose the fix, in line with the surrounding code. For a bug in behaviour, add or
   adjust a test that fails without the fix. Fix `minor` findings only when the fix is trivial, and list the
   others.
2. Leave a finding open, with the reason, when you object to it with a source, or when fixing it needs a
   choice that the issue doesn't make. Never weaken a test or a check to resolve a finding.
3. Run the `ci-green-check` skill and commit with the `create-commit` skill, in the shape that
   [the history allows](#fold-or-add-a-commit). When the working tree already held uncommitted changes in
   step 2, don't commit: leave the fixes next to them and say so. Mark the files the fixes added with
   `git add -N <path>`, so the diff of the second round shows them.
4. Review once more: go back to step 2 with the new diff, a new input folder and a new index, and start new
   reviewers that get nothing from the first round, also not its `findings.md`. The second round checks that
   the fixes hold. Its confirmed findings are reported as open, not fixed: a run has at most **two review
   rounds and one fix round**, so the report always describes code that a reviewer has seen. The user can
   start the skill again for more.
5. When the branch has an open PR, the fixes were committed and the second round confirmed no `blocking`
   finding, push and run the `update-pr` skill. Use `git push --force-with-lease` when pushed commits were
   rewritten and a plain `git push` otherwise, never `--force`. When the lease is refused, someone else pushed:
   leave the commits local and record it.
6. With a confirmed `blocking` finding in the second round, don't push: the fixes may be the cause. The commits
   stay local, and the report says so. Without a PR, don't push and don't open one: that is up to the user,
   through the `create-pr` skill. In both cases, when pushed commits were rewritten, the report says that the
   branch on the remote is behind and needs `git push --force-with-lease`.

### Fold or add a commit

A fix is folded into the commit it corrects as long as nobody was asked to look at that commit. After that it
comes as a new commit, so a reviewer can see what changed since they read the code.

- **Rewrite, and fold the fix in:** a commit that isn't pushed, a commit on a branch without a PR, and a commit
  of a draft PR that was never ready for review.
- **Keep, and add one new commit with the fixes:** a pushed commit of a PR that is or was ready for review,
  also when the PR is a draft again.
- **The branch holds a commit by someone else** (`git log <merge-base>..HEAD --format=%ae` shows another address
  than `git config user.email`): rewrite nothing, and add one new commit.

A draft PR was never ready when `isDraft` is true and its timeline has neither of these events. When the
timeline can't be read, treat the PR as one that was ready.

```bash
gh api repos/<owner>/<repo>/issues/<number>/timeline --paginate --jq '.[].event' | grep -cE '^(ready_for_review|convert_to_draft)$'
```

Fold with one fixup commit per corrected commit and one autosquash. `<onto>` is the merge-base from step 2
when the whole branch may be rewritten, and `origin/<head>` when only the unpushed commits may.

```bash
git commit --fixup=<commit>
GIT_SEQUENCE_EDITOR=true git rebase -i --autosquash <onto>
```

When the rebase stops on a conflict, run `git rebase --abort` and `git reset --soft <HEAD before the fixups>`,
and commit the fixes as one new commit instead. Record it.

## Step 6 — Report

Remove the worktree (`git worktree remove --force <input>/checkout`) and the input folders, and delete the
graph project of a temporary checkout (`delete_project` with `review-pr-<number>`), then report. When a removal
is refused, leave it and name the path or the project that stays behind in the report.

- **Target:** the PR or the branch, the base, the commit that was reviewed, the mode and the number of rounds.
  Also which fallback from step 3 was used, if any.
- **Requirements:** the issue they came from and how it was found, then each one with `met`, `not met` or
  `can't tell`. Without an issue: say that there were no requirements to check against.
- **Findings:** only the confirmed ones, with severity, location and problem, and whether each is fixed (with
  the commit) or open (with the reason or your objection).
- **Not confirmed:** what the verification disproved or couldn't decide, with the reason. This is input for
  [refining the skill](#refine-this-skill), not a list of things to do.
- **Not reviewed:** what the reviewers skipped, untracked files, and files left out of the diff.
- **Decisions taken and steps skipped.**

Give the report in the conversation. Post it on the PR only when the user asked for that, as one comment:

```bash
gh pr comment <number> --body-file <file>
```

- Start it with `<!-- review-pr -->` and a line that says this is an automated first pass and not an approval.
  The body rules of the `create-pr` skill apply: no tool name, no session link, no `Generated with` line.
- When an earlier comment of the user starts with that marker, edit that one instead of adding a second
  (`gh api --method PATCH repos/<owner>/<repo>/issues/comments/<id> -F body=@<file>`).
- When posting fails, keep the report in the conversation and record the failure.

Never approve a PR, request changes on it, dismiss a review or merge it: no `gh pr review`, no `gh pr merge`.
A person decides on the open findings and on merging.

---

## Refine this skill

This is a first version, meant to grow with use. The process lives in this file. What a review looks for and
what it ignores lives in [`pr-reviewer.md`](../../agents/pr-reviewer.md). Rules for one project live in that
project's `REVIEW.md`, which the built-in `/code-review` and Claude Code Review read as well.

- **The same false alarm comes back** (see "Not confirmed" in the reports): when it applies to any project,
  add it to "What not to report". When it belongs to one project, add it to that project's `REVIEW.md`.
- **A bug was found after the review:** add the pattern to the task that should have caught it.
- **A rule for one project only:** put it in that project's `REVIEW.md`, not here. It takes effect once it is
  on the base branch.
- **Patterns for one stack** (Laravel, Symfony, Go): collect them in the issue first. Once there are a few,
  they get a reference file per stack that the reviewer reads when the diff touches that stack.

After a change, review a branch with a planted bug and a missing requirement, and a clean branch: the first
has to report both, the second has to report no findings.

This repository is public: describe patterns in generic terms, without client names or project code.
