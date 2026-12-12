# Go checks

The Go part of the `ci-green-check` skill (`../SKILL.md`). Read it when the repository has a `go.mod`. `../SKILL.md`
discovers which checks exist, drives the fix loop and writes the final report; this reference provides the environment
setup and the exact commands.

> **Prerequisite — Command execution rules apply.**
> The `code:executing-commands` skill (with its Go reference, `references/go.md`) governs how every command in this
> reference must be run: a project task first, then the Compose wrapper (`task dc:run:go-builder -- go …` in Specs
> projects), Docker Compose, a pinned `golang` image, and the host only as a last resort.

## Step 1: Prepare the environment

- **Specs Go projects** ([`specsnl/specs-go-cli-template`](https://github.com/specsnl/specs-go-cli-template)) need no
  setup: every tool runs in a one-off Compose service, and `task dc:run:<service>` prepares the shared cache volume.
  The `tidy:init` task creates a missing `go.sum`.
- **Other projects:** `go mod download` in each module (a vendored module needs none), the way the workflow's setup
  steps do it.
- When the service image is built from the Dockerfile (e.g. `go-builder` with `target: builder-download`) and the
  Dockerfile's `golang` image or `go.mod` changed, rebuild it first (`task dc:build`).

## Step 2: Run the checks

### Find the tools

1. **The Taskfile** — `task checkall` in Specs Go projects: `tidy:check`, `lint`, `lint:docker` (with a Dockerfile),
   `test`, `release:check` and `md:check`. The `go` and `lint` taskfiles are flattened, so the per-tool tasks are
   `tidy:check`, `lint`, `test`, not `go:*`.
2. **The CI workflows** — the steps of the Go jobs, typically:

| Purpose         | CI step                                                  | Fix                                                                          |
|-----------------|----------------------------------------------------------|------------------------------------------------------------------------------|
| Tidy            | `go mod tidy -diff`                                      | `go mod tidy` (`task tidy`)                                                  |
| Lint and format | `golangci-lint run` (or `golangci/golangci-lint-action`) | `golangci-lint run --fix`, `golangci-lint fmt` (`task lint:fix`, `task fmt`) |
| Vet             | `go vet ./...`                                           | —                                                                            |
| Tests           | `go test -race ./...`                                    | —                                                                            |
| Build           | `go build ./...`, per `GOOS` the release ships           | —                                                                            |
| Release config  | `goreleaser check` (or `goreleaser/goreleaser-action`)   | —                                                                            |
| Dockerfile lint | `hadolint Dockerfile`                                    | —                                                                            |

1. **The tool itself** — `go vet`, `gofmt -l`, or a `tool` directive in `go.mod` (`go tool <name>`).

Run golangci-lint with the version CI pins (the `version:` input of `golangci-lint-action`, which the Specs template
keeps in step with its `golangci-lint` Compose image): another version can report different issues.

### Golden files

When a test fails only because a golden file (`testdata/*.golden`) no longer matches output that the change
intended to alter, regenerate the golden files (`task test:update`, or the project's `-update` flag) and read the
diff to confirm every change is intended. Never regenerate them to hide an unintended change.

## Step 3: Hand back

Never get a tool green by weakening it: no `//nolint`, no excluded linters or paths in `.golangci.yml`, no skipped
tests (`t.Skip`). When a failure can't be fixed, report the remaining errors instead (see the
`code:autonomous-execution` skill).

Report per tool the command that actually ran and its result, so `ci-green-check` can drive the fix loop and produce
the final ✅ / ⚠️ report.

Checks that cannot run locally and must be left to CI: release and publish jobs (goreleaser releases, image pushes),
and anything that needs repository secrets.
