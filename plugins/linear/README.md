# Linear plugin

All Specs Linear related skills, instructions, commands/prompts are located in this plugin.

## Installation

Claude: `claude plugin install linear@specs`

## Skills

**linear-intake**:  
Convert raw client input (email, WhatsApp, verbal, or a Linear issue URL) into a properly structured
Linear issue in Specs style. Provide the raw text or a Linear issue URL and this skill drafts a
developer-ready ticket with IST/SOLL structure, acceptance criteria, and QA steps.

**linear-complete-milestone**:  
Execute a whole Linear milestone end-to-end: implement each feature issue on its own branch (local checks, PR,
merge, mark Done), write the `docs/m{X}-evaluation.md` milestone evaluation and promote the milestone base branch to
`main`. For a single issue, use the `implement-issue` skill of the [`github@specs`](../github/README.md) plugin.
