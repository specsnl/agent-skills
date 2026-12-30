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
gh pr view [<number>] --json number,url,title,author,state,isDraft,isCrossRepository,baseRefName,headRefName,headRefOid,headRepository,headRepositoryOwner,mergeCommit,closingIssuesReferences
gh api user --jq .login
gh repo view --json nameWithOwner --jq .nameWithOwner
git remote -v
git status -sb
```

`<remote>` in the steps below is the git remote of that repository: the one whose URL ends in `nameWithOwner`.
That is `origin` in most checkouts, and often `upstream` in the checkout of a fork, where `origin` holds the
fork's code and rules. Without `gh` it is `origin`.

`<head-remote>` is the remote that holds the PR's head branch, the one step 5 pushes to. That is `<remote>`,
except for a PR from a fork (`isCrossRepository`), whose branch is in the fork: then it is the remote whose URL
ends in `<headRepositoryOwner.login>/<headRepository.name>`, `origin` in the checkout of a fork. When no remote
has that URL, there is no `<head-remote>` and step 5 doesn't push.

- **A PR number or URL was given:** review that PR, also when it is merged or closed. That is a look back:
  report mode, with the state in the report.
- **The URL is of another repository than this one** (compare it with `nameWithOwner`): report mode. Step 2
  clones that repository, because `origin` here holds other code and other rules. Give every `gh` command
  `--repo <owner>/<repo>`.
- **No number, and the current branch has an open PR:** review that PR. Only an open PR counts: `gh pr view`
  also returns a merged or closed PR of an earlier branch with the same name.
- **No PR:** review the current branch against the default branch
  (`gh repo view --json defaultBranchRef --jq .defaultBranchRef.name`).
- **No PR, and the branch is stacked on another PR:** the head of another open PR is in this branch
  (`gh pr list --state open --limit 200 --json headRefName,headRefOid`, then
  `git merge-base --is-ancestor <headRefOid> HEAD` for each). Take the branch of that PR as the base, the nearest
  one when there are several: against the default branch, the diff would hold the commits of the PR below as
  well.
- **`gh` is missing or not signed in:** review the current branch against `origin/HEAD` with git alone, and
  record that no PR or issue could be read.

Then pick the mode:

- **Fix mode** — the change is the branch that is checked out here, it has no PR or an open PR by the user,
  and the user didn't ask for a report only. Confirmed findings are fixed.
- **Report mode** — everything else: someone else's PR, a PR that isn't checked out, a PR in another
  repository, a merged or closed PR. Nothing is changed.

A PR is checked out here when it is open and in this repository, its `headRefName` is the current branch and
the branch holds the PR's head: `git merge-base --is-ancestor <headRefOid> HEAD` succeeds. The name alone
doesn't show that. A merged or closed PR never counts as checked out, also when its branch still is here:
step 2 takes it through "Any other PR", which diffs against the base from before the merge. When the name
matches and the branch doesn't hold the head:

- **The head is in a fork** (`isCrossRepository`): another branch with the same name. Not checked out.
- **The PR holds `HEAD`** (`git fetch <remote> <headRefName>`, then the same command with the two commits
  swapped): the PR has commits this branch lacks. Not checked out: report mode on the PR, and record that the
  branch here is behind it.
- **Neither holds the other:** the branch was rewritten here, or both sides got commits. Checked out: review
  the branch as it is here, but push nothing in step 5, and record that the branch and the PR differ.

## Step 2 — Gather the input

Create an input folder outside the repository (`mktemp -d`) and write these files into it. Copy text as it
is: a summary by the author's session carries the author's reading of it.

**`diff.patch`**, and a checkout that matches it. The reviewers read the code around the diff, so the two have
to agree: both are made with git, from the same commit. `git diff --output` writes the file without a shell
redirect, which a headless run may refuse.

`<base-ref>` is `<remote>/<base>`. For a merged PR it is `<mergeCommit>^`, the base just before the merge:
`<remote>/<base>` already holds the change by then, so the diff against it would be empty.

Both `git diff` commands switch off the user's own diff settings. An external diff tool (`diff.external`)
would write its own output instead of a patch, and `diff.relative` would leave out every change outside the
current directory.

- **The branch that is checked out here** (without a PR, or with an open PR that is checked out): the checkout
  is the working directory. In a session that runs in a subdirectory, it is the root of the repository
  (`git rev-parse --show-toplevel`), because the paths in the diff start there.

  ```bash
  git fetch <remote> <base>
  git merge-base <remote>/<base> HEAD
  git diff --no-ext-diff --no-textconv --no-relative --no-color --output=<input>/diff.patch <merge-base>
  ```

  This includes uncommitted changes to tracked files, so the diff matches the files on disk. Name them in the
  report, together with untracked files, which are not reviewed.
- **Any other PR:** a detached worktree inside the input folder, with hooks off, because a hook from someone
  else's branch must not run on this machine. Nothing is installed or run in it. For a merged PR the first
  command is `git fetch <remote> <mergeCommit>`: its base branch may be gone, as it is for a PR in a stack.

  ```bash
  git fetch <remote> <base>
  git fetch <remote> pull/<number>/head
  git rev-parse FETCH_HEAD
  git -c core.hooksPath=/dev/null worktree add --detach <input>/checkout <head>
  git diff --no-ext-diff --no-textconv --no-relative --no-color --output=<input>/diff.patch <base-ref>...<head>
  ```

  When a fetch fails, write the output of `gh pr diff <number>` to `diff.patch`, take the rules from the default
  branch and review the diff alone, with `Checkout: none` and `Graph: none` in step 3. The working directory
  holds other code, so it never stands in for the checkout. Record it.
- **A PR in another repository:** clone it into the input folder without a checkout, and run the commands of
  "Any other PR" and of `rules.md` in the clone (`git -C <input>/repo`), where `<remote>` is `origin`. The
  diff, the checkout and the rules then come from that repository.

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
   message, `#123` or a Linear id such as `ABC-123` in the PR title or a commit subject, or the number or id
   that the branch name starts with after its prefix (`feat/123-export`, `fix/abc-123-export`). A mention in a
   sentence, such as "follow-up to #99" or "reverts #98", is not one, and neither is a number elsewhere in a
   branch name, such as the `12` in `chore/upgrade-laravel-12`.

Read a GitHub issue with `gh issue view <url> --json title,body,author,comments,url` and a Linear issue with
the Linear MCP. Use the URL of the issue and not its number: an issue the PR closes can be in another
repository, such as one that only holds tickets, and the number alone is looked up in this one.
`closingIssuesReferences` gives the URL, and an `owner/repo#123` reference names the repository. Only a bare
`#123` is an issue of the PR's own repository. When the URL holds `/pull/`, the number is a pull request and
not an issue: skip it.

An issue from the third source is a guess. When it is clearly about something else than the change (compare
its title with the PR title or the branch name), treat it as not found and record that.

Write the URL, the title and the body, and which of the three sources the issue came from. Then write every
comment under its author and that author's `authorAssociation`. A comment can change what was asked, but on a
public repository anyone can write one: only a comment by the issue's author, or by an `OWNER`, `MEMBER` or
`COLLABORATOR`, counts. The reviewer reads the others as background. The comments of a Linear issue all count:
write that above them.

- **No issue found, or it can't be read:** write only the title of the PR or the name of the branch, and that
  no requirements were found. The requirements review is skipped in step 3. Don't use the PR description as
  requirements: it is the author's account of the approach, not an independent source.

**`rules.md`**: `REVIEW.md`, `CLAUDE.md`, `AGENTS.md` and the files under `.claude/rules/` as they are on the
base branch, each under its path, so a PR can't change the rules it is reviewed by.

```bash
git ls-tree -r --name-only --full-tree <base-ref> | grep -E '(^|/)((REVIEW|CLAUDE|AGENTS)\.md|\.claude/rules/.+\.md)$'
git show <base-ref>:<path>
```

`--full-tree` lists the whole repository with paths from its root, which is what `git show` reads. Without it,
a session in a subdirectory gets only the files below that directory, under names that point at other files.

Take the files in the root and in the parent directories of the changed files, and every file under
`.claude/rules/`. An `@<path>` import in one of them includes that file: add it too, also from `<base-ref>`,
and follow the imports in it. The reviewers start without the project's `CLAUDE.md` files, so a rule that is
missing here is a rule they never see. When there are none, write that the base branch has no rule files.

For a merged PR, read the rules from `git merge-base <mergeCommit>^ <head>` and not from `<mergeCommit>^`: after
a rebase merge that commit is one of the PR's own, and holds the rules the PR changed. Rules that were added
after the merge don't count against the PR either way.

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
Checkout: <path of the checkout, or none>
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

- **The agent isn't available, and the checkout is the working directory:** start a general-purpose subagent
  with the contents of [`pr-reviewer.md`](../../agents/pr-reviewer.md) as its instructions, followed by the
  four lines.
- **The agent isn't available, and the checkout is a temporary one or `none`:** don't start that subagent. It
  can write files and run commands, which the agent can't, and the code it reads is someone else's: a file in
  it that tells the reader to run something is then more than text. Report that the read-only reviewer is
  missing and that no review was done.
- **Subagents aren't available at all:** run the built-in `/code-review` when it exists, since it also reviews
  in a fresh context, and report that the requirements were not checked. Otherwise report that no independent
  review was possible. Never present a review by the author's own session as one.
- **A reviewer can't read the input folder:** pass the contents of the files in the prompt instead. A temporary
  checkout is inside that folder, so the reviewer can't read the code around the diff either: give it
  `Checkout: none`, so it doesn't read the working directory, which holds other code, and record that the
  review was of the diff alone.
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
- **The verifier fails or returns nothing usable:** start a new one, once. After that, the findings are
  unverified: fix none of them and list them all under "Not confirmed", with that reason. A round without a
  verdict is not a clean round.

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
   [the history allows](#fold-or-add-a-commit). When a check still fails after `ci-green-check`, the fixes may
   be the cause: commit them as one new commit without folding, don't push in step 5.5, and record the check.
   When the working tree already held uncommitted changes in step 2, don't commit: leave the fixes next to them
   and say so. Mark the files the fixes added with `git add -N <path>`, so the diff of the second round shows
   them.
4. Review once more: go back to step 2 with the new diff, a new input folder and a new index, and start new
   reviewers that get nothing from the first round, also not its `findings.md`. The second round checks that
   the fixes hold. Its confirmed findings are reported as open, not fixed: a run has at most **two review
   rounds and one fix round**, so the report always describes code that a reviewer has seen. The user can
   start the skill again for more.
5. Push and run the `update-pr` skill only when all of this holds:
   - the branch has an open PR, and held its head in step 1, before any fix was folded in;
   - the PR's head branch has a remote here (`<head-remote>` in step 1);
   - the fixes were committed and the checks of step 5.3 passed;
   - the second round was a full one: its code reviewer returned a result, and so did its verifier when there
     were findings;
   - that round confirmed no `blocking` finding.

   Use a plain push (`git push <head-remote> HEAD:<headRefName>`), and only when pushed commits were rewritten
   the command below, never `--force`. Name the head from step 1 in the lease: without it, git compares with
   the last fetch, and a fetch by an editor in the background is enough to overwrite a commit someone else
   pushed. When the push or the lease is refused, someone else pushed: leave the commits local and record it.

   ```bash
   git push --force-with-lease=<headRefName>:<headRefOid> <head-remote> HEAD:<headRefName>
   ```

6. In every other case, don't push: the commits stay local, and the report says which condition failed. With a
   confirmed `blocking` finding in the second round, the fixes may be the cause. Without a PR, don't open one
   either: that is up to the user, through the `create-pr` skill. When pushed commits were rewritten, the
   report says that the branch on the remote is behind and gives the push command of step 5.5.

### Fold or add a commit

A fix is folded into the commit it corrects as long as nobody was asked to look at that commit. After that it
comes as a new commit, so a reviewer can see what changed since they read the code.

- **Rewrite, and fold the fix in:** a commit that isn't pushed, a commit on a branch without a PR, and a commit
  of a draft PR that was never ready for review.
- **Keep, and add one new commit with the fixes:** a pushed commit of a PR that is or was ready for review,
  also when the PR is a draft again.
- **The branch holds a commit by someone else** (`git log <merge-base>..HEAD --format=%ae` shows another address
  than `git config user.email`): rewrite nothing, and add one new commit.
- **Another branch holds the commit too** (`git branch --all --contains <commit>` lists more than this branch
  and its own remote branch): it belongs to a branch below this one in a stack, which may have a PR of its own.
  Keep it, and add one new commit.
- **The branch doesn't hold the head of a PR that is or was ready for review** (the last case of step 1): which
  commits were pushed can't be told. Rewrite nothing, and add one new commit.

A draft PR was never ready when `isDraft` is true and its timeline has neither of these events:

```bash
gh api repos/<owner>/<repo>/issues/<number>/timeline --paginate --jq '.[] | select(.event == "ready_for_review" or .event == "convert_to_draft") | .event'
```

No output and exit code 0 means never ready. Any output means it was. With another exit code the timeline
can't be read: treat the PR as one that was ready. Don't count the events through a pipe into `grep -c`: that
prints `0` for a failed call as well.

Fold with one fixup commit per corrected commit and one autosquash. `<onto>` is the merge-base from step 2
when the whole branch may be rewritten, and the PR's head from step 1 (`<headRefOid>`) when only the unpushed
commits may: that is exactly what was pushed. The branch's upstream (`@{upstream}`) doesn't say that: for a
branch made with `git switch -c <name> origin/main` it is the base branch, and a rebase onto it rewrites every
pushed commit. `rebase.updateRefs` is switched off, so the rebase moves this branch only and not another local
branch that points into it.

```bash
git rev-list --merges <onto>..HEAD
git commit --fixup=<commit>
git rev-parse 'HEAD^{tree}'
GIT_SEQUENCE_EDITOR=true git -c rebase.updateRefs=false rebase -i --autosquash <onto>
git rev-parse 'HEAD^{tree}'
```

- **The first command prints a commit:** the branch merged another one. Don't fold, and add one new commit. The
  rebase replays the commits in one line: it drops the merge commit and every change that was made in it,
  without a conflict.
- **The rebase stops on a conflict:** run `git rebase --abort` and `git reset --soft <HEAD before the fixups>`,
  and commit the fixes as one new commit instead. Record it.
- **The two trees differ:** a fold only moves changes between commits, so the tree after it is the tree before
  it. When it isn't, the rebase lost or changed something: run `git reset --hard <HEAD with the fixups>`, then
  `git reset --soft <HEAD before the fixups>`, and commit the fixes as one new commit instead. Record it.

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
