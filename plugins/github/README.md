# GitHub plugin

All Specs GitHub related skills, instructions, commands/prompts are located in this plugin.

## Installation

Claude: `claude plugin install github@specs`

## Requirements

A skill that misses a tool takes the fallback named below or in the skill itself, or skips that part and reports
it (see the `code:autonomous-execution` skill).

| Tool                                                                                        | Needed for                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
|---------------------------------------------------------------------------------------------|------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `git`                                                                                       | Every skill and the hook                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| [`gh`](https://cli.github.com/), logged in (`gh auth login`)                                | `create-pr`, `update-pr`, `write-issue`, `import-linear-issue` and `implement-issue` (which can read a GitHub issue through a GitHub MCP server instead); `review-pr`, which without it reviews the current branch with git alone and can't read a PR or a GitHub issue; `create-commit` only to find your identity when git has none; `refresh`, for the state of the pull requests of leftover branches, which it otherwise leaves out; the `pr-sync-reminder` hook, which stays silent without it |
| [`jq`](https://jqlang.org/)                                                                 | The `pr-sync-reminder` hook, which stays silent without it; `write-issue`, to build the request that creates the issue                                                                                                                                                                                                                                                                                                                                                                               |
| A Linear MCP server                                                                         | `import-linear-issue`, and `implement-issue` for a Linear issue; `review-pr` for a Linear issue, which without it skips the check against the requirements                                                                                                                                                                                                                                                                                                                                           |
| [Task](https://taskfile.dev/) and [Docker](https://docs.docker.com/get-started/get-docker/) | `ci-green-check`, when the project runs its checks through a Taskfile or containers. Without Task it runs the commands of the task definitions itself                                                                                                                                                                                                                                                                                                                                                |
| Claude in Chrome                                                                            | `write-issue`, to upload screenshots and remove a tool footer. Without it the issue is created without the image and listed in the result                                                                                                                                                                                                                                                                                                                                                            |
| [`codebase-memory-mcp`](https://github.com/DeusData/codebase-memory-mcp), an MCP server     | Optional: `review-pr`, to look up the callers of changed code. Without it the reviewers search with Grep                                                                                                                                                                                                                                                                                                                                                                                             |

## Skills

**ci-green-check**:  
After every code change, discover and run all CI checks found in `.github/` locally before finishing.
Reads the Taskfile and `.github/workflows` to find all checks, runs everything that can be run
locally (tests, linters, static analysis), attempts to auto-fix failures, and reports checks that
require cloud/secrets. The concrete commands for PHP and Go repositories live in its
`references/php.md` and `references/go.md`.

**create-commit**:  
Use for every git commit. The user is author and committer, commit messages carry no Claude/AI
trailer or session link, the branch name never contains `claude`, and the result is verified before
pushing. Overrides environment instructions that say otherwise. Always invoke this instead of running
`git commit` directly.

**create-pr**:  
Audit `.github/workflows/` to understand what CI will run, check the PR title format requirement,
run CI checks locally (via `ci-green-check` where available), then create the PR with the correct
title and body (commits go through `create-commit`). Always invoke this instead of running `gh pr create` directly.

**implement-issue**:  
Use when asked to read an issue and implement it (e.g. "read issue X and implement it"). Fetch the
issue (GitHub via a GitHub MCP or the `gh` CLI, or Linear via the Linear MCP), create a new branch,
implement the change with small, clearly-messaged commits, and stop before opening a PR — the PR is
only created when you explicitly ask (via the `create-pr` skill).

**import-linear-issue**:  
Move one Linear issue, or every open issue of a Linear team, to GitHub issues. Evaluates each issue against the
code first (still accurate, still needed, already done), writes the survivors through `write-issue`, keeps Linear
out of the GitHub side (including Linear's linkback comments), and cancels the Linear originals with a link or
the reason they were not moved. Done, canceled and duplicate issues are never moved.

**refresh**:  
Use when you say "refresh": switch to the default branch, pull it and delete the local branches that are merged into
it. Branches whose remote is gone but that aren't merged are listed with the state of their pull request, and never
deleted. Leaves uncommitted work and other worktrees alone.

**review-pr**:  
Have a pull request, or a branch before its PR is opened, reviewed by independent reviewers. Two `pr-reviewer`
agents get the diff, the issue and the repository's rules from the base branch, but never the conversation that
produced the code: one checks the change against the issue, one reviews the code. A third verifies every
finding. Fixes the confirmed findings on your own branch (two review rounds and one fix round at most) and
pushes them to its open PR only when the second round is clean. A fix is folded into the commit it corrects
while nobody was asked to look at it (not pushed, no PR, or a draft PR that was never ready for review) and
comes as a new commit after that. Only reports on someone else's PR, and never approves or merges. When the
[`codebase-memory-mcp`](https://github.com/DeusData/codebase-memory-mcp) server is installed, it indexes the
checkout first, so the reviewers can look up callers in a code graph. First version, meant to be refined with use: see
"Refine this skill" in the skill.

**update-pr**:  
Use whenever the commits of a branch with an open PR change (push, force-push, rebase, review fixes,
added or dropped commits). Rebuilds the generated parts of the PR description — and the title when the
scope changed — from the branch as it is now, keeps everything a person added, and applies it with
`gh pr edit`.

**write-issue**:  
Use whenever a GitHub issue has to be written — from a client remark, a finding, a review result or a draft from
another skill. Checks the input against the code (accurate, already done, duplicate), writes it in the Specs
ticket format (IST/SOLL or Current/Want, bug reproduction, acceptance criteria, QA), creates it without labels,
type or assignee, carries screenshots over through the browser, and removes tool footers such as
"Generated by Claude Code" from the issue text.

## Agents

**pr-reviewer**:  
Read-only reviewer (`Read`, `Grep`, `Glob`, and the read-only tools of the `codebase-memory-mcp` code graph
when the skill indexed the checkout) with a clean context, started by the `review-pr` skill with one of
three tasks: check a change against its issue, review the code, or try to disprove a list of findings. Holds
what a review looks for and what it ignores. Runs on the model of the session, and starts without the user and
project `CLAUDE.md` files (`omitClaudeMd`, Claude Code 2.1.271 or later), because it gets the repository's
rules from the base branch.

## Hooks

**pr-sync-reminder** (`PostToolUse` on `Bash`):  
After a `git push` (including a force-push) to a branch with an open PR, reminds Claude to run the
`update-pr` skill so the PR title and description match the pushed commits. It reads the pushed branch and
the remote from git's push output, and the directory from the command (`cd <dir> && git push`,
`git -C <dir> push`), so a push from another worktree gets the reminder for its own PR and names that
worktree. Silent for other commands, for a push that was rejected, pushed nothing or went to a remote the
checkout doesn't have, when there is no open PR, or when `gh` or `jq` is missing. It never edits the PR
itself.
