# Specs CLI plugin

Skills for projects that were scaffolded with the [specs CLI](https://github.com/specsnl/specs-cli) from one of its
templates, whatever the stack.

## Installation

Claude: `claude plugin install specs-cli@specs`

It builds on the `code` plugin (`executing-commands`, `autonomous-execution`) and the `github` plugin
(`ci-green-check`, `create-commit`, `create-pr`).

## Requirements

A skill that misses a tool takes the fallback named below or in the skill itself, or skips that part and reports
it (see the `code:autonomous-execution` skill).

| Tool                                                                                        | Needed for                                                                                                                                                                      |
|---------------------------------------------------------------------------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| [`specs`](https://cli.specs.dev/docs/installation/)                                         | `sync-template`, to render the template. Without it, add a `specs` wrapper to the `PATH` that runs the `ghcr.io/specsnl/specs-cli` image with the temporary directories mounted |
| `git`                                                                                       | `sync-template`, for the three-way merge                                                                                                                                        |
| [`jq`](https://jqlang.org/)                                                                 | `sync-template`, to read and change the record. Without it, edit the JSON by hand                                                                                               |
| [`gh`](https://cli.github.com/), logged in (`gh auth login`)                                | `sync-template`, to find an earlier sync or scaffold issue, and for the pull request. Without it the skill uses the git history only                                            |
| [Task](https://taskfile.dev/) and [Docker](https://docs.docker.com/get-started/get-docker/) | `sync-template`, for the checks of the project, as its Taskfile defines them                                                                                                    |

## Skills

**sync-template**:  
Bring a project up to date with the template it was scaffolded from, turn an option of that template on or off later,
or carry a rename through. Renders the template at the old and the new commit and merges the difference into the
project, so the project's own changes stay. Works out the base commit and the values from the history when they aren't
recorded, and compares file by file when a project never had a base. Ends with commits on a branch, and opens a pull
request only when asked.

It keeps a record in the project, `.specs-template.json`, with the template, the commit it is in sync with and the
values of its variables. `references/record.md` describes the format and how a template ships the file itself.
