---
name: import-linear-issue
description: >
  Use this skill to move Linear issues to GitHub issues — one issue ("import ABC-123 into GitHub") or every
  open issue of a Linear team ("migrate team ABC to GitHub issues", "zet de Linear issues van team ABC over naar
  GitHub"). Evaluates each issue against the code before it moves (still accurate? still needed? already
  done?), writes the survivors as new GitHub issues through the `write-issue` skill, leaves Linear out of the
  GitHub side entirely, and cancels the Linear originals with a link or the reason they were not moved.
  Done, canceled and duplicate issues are never moved.
---

# Import Linear issues into GitHub

Move Linear issues to GitHub the same way every time: evaluate first, then rewrite, then close the loop in
Linear. Writing the GitHub issue itself — format, quality gate, creating, screenshots, footer removal — is owned
by the `write-issue` skill of this plugin; this skill owns everything around it.

Follow the `code:autonomous-execution` skill (`plugins/code/skills/autonomous-execution/SKILL.md`): never stop to
ask, take the default written next to each situation and record decisions and skipped parts in the result under
`## Decisions and skipped steps`.

---

## Conventions

| Topic                          | Rule                                                                                                                                                                                                      |
|--------------------------------|-----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Scope                          | Issues whose status type is `triage`, `backlog`, `unstarted` or `started`. Never `completed`, `canceled` or `duplicate`.                                                                                  |
| Writing the GitHub issue       | The `write-issue` skill, with its rules: Specs ticket format in English (a team's own ticket-format skill, such as `linear-intake-<team-key>`, takes precedence), no labels, type, assignee or milestone. |
| Linear on GitHub               | **Never** mention Linear, the Linear identifier or the team key on GitHub — not in titles, bodies or comments.                                                                                            |
| Not carried over               | Assignee, priority, estimate, cycle, Linear project and milestone, status. The GitHub issue is simply open.                                                                                               |
| Linear comments                | Fold decisions and useful context into the issue in your own words; no verbatim copies, no author names.                                                                                                  |
| Relations                      | Parent and sub-issue → GitHub sub-issues. Blocks and related → a `Depends on #n` or `Related: #n` line in the body when both sides move.                                                                  |
| Linear original                | A comment with the GitHub link(s), or the reason it wasn't moved with the evidence; the GitHub issue(s) as link attachments; status **Canceled**. Never delete a Linear issue.                            |
| Linear linkback comments       | A GitHub link attached in Linear makes Linear's GitHub integration (`linear-code[bot]`) post a `<!-- linear-linkback -->` comment on the GitHub issue. Keep the attachment; delete that bot comment.      |
| Language of the Linear comment | The language the team's tickets are written in; English by default.                                                                                                                                       |

---

## Step 1 — Resolve the input and the target repository

**What to import:** a Linear identifier or URL means one issue; a team key or name means every open issue of the
team. Resolve the team with the Linear MCP (`list_teams` with a `query`).

**Target repository**, in this order:

1. The repository the user names.
2. A mapping in the project's instructions (`CLAUDE.md` / `AGENTS.md`), e.g. `Linear team ABC: owner/repo`.
3. The current working directory's GitHub remote, when the repository's issues or pull requests already reference
   the team key (`gh pr list --state all --search "<KEY>-"`).
4. GitHub pull request links on the team's completed issues (`get_issue` attachments): when they all point at one
   repository, that repository.

**Default:** ask when someone can answer, offering the best candidate from the list above as the recommended
option. Without an answer and without exactly one candidate, import nothing and report the open question —
creating issues in the wrong repository is worse than creating none.

Attach and clone the repository (`git clone --depth 1`) for the code checks.

---

## Step 2 — Inventory

- **Linear:** `list_issue_statuses` for the team, then `list_issues` per state type (`triage`, `backlog`,
  `unstarted`, `started`), following `cursor` while `hasNextPage`. For each issue: `get_issue` with
  `includeRelations: true`, `list_comments` (`get_issue` has no discussion), and `extract_images` for every
  embedded image.
- **GitHub:** issues in all states (skip pull requests), open pull requests with their head branches, and the
  default branch.

---

## Step 3 — Evaluate every issue

Check each issue against the code as `write-issue` step 2 describes, and decide a verdict with **evidence** (file
and line, commit SHA and date, pull request number):

| Verdict               | When                                                                       | Action                                   |
|-----------------------|----------------------------------------------------------------------------|------------------------------------------|
| Move                  | Still accurate and still needed                                            | Write it with `write-issue`              |
| Move — rewritten      | Needed, but the description is outdated, vague or empty                    | Write it against the current code        |
| Move — split          | Several topics, or a quick fix plus a larger feature                       | One GitHub issue per topic, cross-linked |
| Don't move — done     | The default branch already does it, or a GitHub issue or PR covers it      | Cancel in Linear with the evidence       |
| Don't move — obsolete | No longer relevant: feature removed, approach abandoned                    | Cancel in Linear with the reason         |
| Unclear               | No description and no derivable intent, or a choice only a person can make | Question (below)                         |

Also:

- Read every Linear comment: a later comment often changes the scope ("remove it first, build it later").
- For `started` issues, look for a branch or pull request (the Linear `gitBranchName`, PR attachments); mention a
  pull request as `#n` in the body and flag the issue in the report — someone may still be working on it.

Share the evaluation table (identifier, verdict, one-line reason) before creating anything.

**Questions and their defaults:**

| Question                                 | Default without an answer                                                                                              |
|------------------------------------------|------------------------------------------------------------------------------------------------------------------------|
| What did an unclear issue mean?          | Don't move it and leave it untouched in Linear; list it in the result.                                                 |
| Split an issue or not?                   | Split when it holds a quick fix plus a larger feature; otherwise keep it as one issue.                                 |
| Is a "done" or "obsolete" verdict right? | Follow the verdict when the evidence is concrete (commit, file, covering issue); otherwise treat the issue as unclear. |

Ask them together, one question per issue, when someone can answer.

---

## Step 4 — Write the GitHub issues

For every issue that moves, run the `write-issue` skill with the Linear title, description, comments, images and
your evaluation evidence as its input, and the resolved repository as its target. Run its steps 1–6 (up to the
hand-over point), then:

- add cross-links between split issues and `Depends on` / `Related` lines,
- create sub-issues for Linear parent and sub-issue pairs.

Hold `write-issue` steps 7–8 until step 6 below.

---

## Step 5 — Close out Linear

For every Linear original:

1. `save_comment`:
   - moved: `Moved to GitHub: <url> — <title>`, one line per GitHub issue when split, plus one line on what was
     verified when that helps;
   - not moved: `Not migrated to GitHub: <already done | no longer needed>.` plus the evidence.
2. `save_issue` with `state: "Canceled"`, and for moved issues
   `links: [{url, title: "GitHub #<n> <title>"}]`.

Unclear issues that weren't moved stay untouched.

---

## Step 6 — Clean up GitHub

1. Wait about 15 seconds, then delete the linkback comments that step 5 triggered:

   ```bash
   for n in <numbers>; do
     gh api "repos/<owner>/<repo>/issues/$n/comments" \
       --jq '.[] | select(.user.login == "linear-code[bot]" and (.body | contains("linear-linkback"))) | .id' \
       | while read -r id; do gh api -X DELETE "repos/<owner>/<repo>/issues/comments/$id"; done
   done
   ```

2. Run `write-issue` steps 7–8 for every created issue: remove tool footers (the last write to each body) and
   verify.
3. Also verify for every created issue: no comments left, and no `Linear` or `<KEY>-<number>` in the body
   (`grep -ciE 'linear|<KEY>-[0-9]'` must print `0`).
4. In Linear, `list_issues` for the team per open state type returns only the issues deliberately left behind;
   every canceled original has its comment (and link attachments when moved).

---

## Step 7 — Report

One table: Linear identifier → verdict → GitHub issue(s). Then `## Decisions and skipped steps`:

- issues left in Linear and why,
- `started` issues (someone may still be working on them),
- screenshots or footers that couldn't be handled,
- follow-ups in the repository that still assume Linear — a pull request title check that requires the team key,
  branch naming rules, PR templates. Report them; changing them is a separate issue (write it with `write-issue`
  when the user asks).
