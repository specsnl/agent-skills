---
name: refresh
description: >
  Use this skill when the user says "refresh", "refresh the repo", "refresh a branch", "sync main" or "clean up the
  merged branches": switch to the default branch, pull it, and delete the local branches that are merged into it.
  Branches whose remote is gone but that aren't merged are listed with the state of their pull request, never
  deleted. Not for `task refresh`, which reinstalls a project's dependencies, and not for rebasing a feature branch.
---

# Refresh

Bring the local clone in line with the remote: the default branch is checked out and up to date, and merged branches
are gone. Nothing that exists only locally is ever lost.

Follow the `code:autonomous-execution` skill (`plugins/code/skills/autonomous-execution/SKILL.md`): a step that can't
run safely is skipped and reported, and the other steps still run.

## Step 1 — Fetch and look

```bash
git fetch --prune
git symbolic-ref --short refs/remotes/origin/HEAD   # the default branch, as origin/<default>
git status --short --branch
git worktree list
```

When `origin/HEAD` isn't set, run `git remote set-head origin --auto` and ask again.

## Step 2 — Update the default branch

Normally:

```bash
git switch <default>
git pull --ff-only
```

Don't switch in these situations. Update the default branch the way the table says and go on with step 3:

| Situation                                                        | What to do                                                                                                                                                      |
|------------------------------------------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Uncommitted changes, or a merge, rebase or cherry-pick under way | Stay on the branch and run `git fetch origin <default>:<default>`. Never stash or discard anything. Untracked files alone don't count: git keeps them           |
| `<default>` is checked out in another worktree                   | Stay here. Run `git -C <that worktree> pull --ff-only` when it is clean, otherwise leave it: another session may be working there                               |
| The session works in a linked worktree                           | Stay on its branch and update `<default>` with one of the two ways above                                                                                        |
| `<default>` has local commits, so the pull isn't a fast-forward  | Leave it as it is and list those commits (`git log --oneline origin/<default>..<default>`). Use `origin/<default>` instead of `<default>` in the next two steps |

## Step 3 — Delete the merged branches

```bash
git branch --merged <default>
```

Delete each branch it lists with `git branch -d <branch>`, except:

- `<default>` itself and the current branch (marked `*`);
- a branch checked out in another worktree (marked `+`): report it with its path, and leave the worktree alone.

Never use `-D`. When `-d` refuses a branch, keep it and report it. Never delete a branch on the remote.

## Step 4 — List the branches that are gone but not merged

A squash merge, a rebase after the merge or a closed pull request leaves a branch that git doesn't see as merged. It
can still hold commits that exist nowhere else.

```bash
git for-each-ref --format='%(refname:short) %(upstream:track)' refs/heads | grep -F '[gone]'
```

For each one that step 3 didn't delete:

```bash
git log --oneline <default>..<branch>
gh pr list --head <branch> --state all --json number,state,url,headRefOid
git rev-parse <branch>
```

Don't delete these. When the pull request is merged and its `headRefOid` equals the local commit, say that the branch
holds nothing extra. Otherwise say that it has commits the pull request doesn't. Without `gh`, list the branches
without the state of their pull request.

## Result

Keep the report short:

- the default branch, and how many commits came in;
- the deleted branches, each with the commit it pointed to, so `git branch <name> <commit>` brings it back;
- a table of the gone but unmerged branches: branch, pull request and its state, and whether it has commits of its own.
  Ask which ones may go. Without an answer they all stay;
- anything skipped, and why.
