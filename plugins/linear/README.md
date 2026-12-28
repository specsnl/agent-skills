# Linear plugin

All Specs Linear related skills, instructions, commands/prompts are located in this plugin.

## Installation

Claude: `claude plugin install linear@specs`

## Requirements

A skill that misses a tool takes the fallback named below or in the skill itself, or skips that part and reports
it (see the `code:autonomous-execution` skill).

| Tool                                                                   | Needed for                                                                                                                                              |
|------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------|
| A Linear MCP server                                                    | Both skills, to read, create and update Linear issues. `linear-complete-milestone` reports that it needs it and ends                                    |
| `git` and [`gh`](https://cli.github.com/), logged in (`gh auth login`) | `linear-complete-milestone`, which commits, opens and merges pull requests through the `github` plugin (`ci-green-check`, `create-commit`, `create-pr`) |

## Skills

**linear-intake**:  
Convert raw client input (email, WhatsApp, verbal, or a Linear issue URL) into a properly structured
Linear issue in Specs style. Provide the raw text or a Linear issue URL and this skill drafts a
developer-ready ticket with IST/SOLL structure, acceptance criteria, and QA steps.

**linear-complete-milestone**:  
Execute a whole Linear milestone end-to-end: implement each feature issue on its own branch (local checks, PR,
merge, mark Done), write the `docs/m{X}-evaluation.md` milestone evaluation and promote the milestone base branch to
`main`. For a single issue, use the `implement-issue` skill of the [`github@specs`](../github/README.md) plugin.
