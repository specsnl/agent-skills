# Go layer

The Go part of the `update-project` skill (`../SKILL.md`). It applies when the repository tracks a `go.mod`. Run
every command through `code:executing-commands` (its Go reference): in Specs projects `task dc:run:go-builder -- go <args>` when there is no specific task.

## Detect

1. **Modules:** every tracked `go.mod` (`git ls-files go.mod '*/go.mod'`), and a `go.work` with its `use`
   directories. Record the `go` and `toolchain` directives of each.
2. **Hugo modules:** a `go.mod` in a Hugo site (next to a `hugo.toml` / `hugo.yaml` / `hugo.json`, or a
   `config.toml` with a Hugo `theme` or `module` section), e.g. the template's optional `docs/go.mod` with the Hextra
   theme. Hugo modules are updated with Hugo, not with `go get`, and their `go` directive is left alone.
3. **Application or library**, per module: an application builds a binary — a `package main` outside `example/`,
   `examples/` and `testdata/` (`git grep -l '^package main$' -- '<dir>/*.go'`), or a `.goreleaser.yml`. A module
   without one is a library.
4. **Vendoring:** a tracked `<dir>/vendor/modules.txt`.
5. **Tool dependencies:** `tool` directives in `go.mod` (Go 1.24+; `go mod edit -json` shows them under `Tool`), or a
   `tools.go` with the `tools` build tag that imports the tools.
6. **Go version pins** outside `go.mod`: `golang` images (Dockerfile `FROM`, Compose `image:`, workflow
   `container:`), `.go-version`, the `golang` line of `.tool-versions`, and the `go-version` inputs of
   `actions/setup-go` (`go-version-file: go.mod` follows `go.mod` by itself).

## Specs conventions

Specs Go projects follow [`specsnl/specs-go-cli-template`](https://github.com/specsnl/specs-go-cli-template), as
described in the Go reference of `code:executing-commands`: flattened `tidy`, `tidy:check`, `test`, `test:update`,
`lint`, `lint:fix`, `fmt` and `checkall` tasks, the `dc:run:<service>` wrapper, profile-gated tool services
(`go-builder`, `golangci-lint`, `goreleaser`, `hadolint`, `node`, `hugo`) with a shared `cache` volume, and `go.mod`
as the single Go pin: an exact `go 1.27.4` directive without a `toolchain` line, read by CI through
`go-version-file: go.mod`. Its pins carry `# Latest version: <url>` comments, and the golangci-lint image is kept in
step with the `golangci-lint-action` `version:` in `ci.yml`. The template has no `up`, `refresh`, `reset` or update
task; its `cleanup` task runs `git clean`, so never use it.

## Command reference

| Action                     | Specs template task              | Other projects                                                                        |
|----------------------------|----------------------------------|---------------------------------------------------------------------------------------|
| Install from the lock file | —                                | `go mod download`                                                                     |
| Tidy                       | `task tidy`                      | `go mod tidy`                                                                         |
| Check that go.mod is tidy  | `task tidy:check`                | `go mod tidy -diff`                                                                   |
| Update modules             | —                                | `go get -u -t ./...`                                                                  |
| Lint / fix / format        | `task lint` / `lint:fix` / `fmt` | `golangci-lint run` / `golangci-lint run --fix` / `golangci-lint fmt` (or `gofmt -w`) |
| Tests                      | `task test`                      | `go test -race ./...`                                                                 |
| Run the project checks     | `task checkall`                  | the checks `github:ci-green-check` finds (see [Checks](#checks))                      |
| Rebuild the tool images    | `task dc:build`                  | `docker compose --profile '*' build --pull`                                           |
| Update Hugo modules        | —                                | `hugo mod get -u` in the site directory                                               |
| Tidy Hugo modules          | `task docs:mod:tidy`             | `hugo mod tidy` in the site directory                                                 |
| Build the docs site        | `task docs:build`                | `hugo --minify` in the site directory                                                 |

## Credentials

None: private Go modules aren't supported yet. When `go mod download` or `go get` fails on a module that needs
credentials (e.g. `terminal prompts disabled`, `410 Gone` from the proxy, `GOPRIVATE` hints), skip the Go modules
step, record the module and the error, and continue.

## Install from the lock files

`go mod download` in each module (`task dc:run:go-builder -- go mod download` in Specs projects). A vendored module
needs no download.

## Checks

The Go version and Go modules steps run the project checks, so they are skipped when the environment can't be
prepared; the Hugo modules step only builds the site. `task checkall` in Specs projects: `tidy:check`, `lint`, `lint:docker` (with a Dockerfile), `test`,
`release:check` and `md:check`. Otherwise the checks `github:ci-green-check` finds in the Taskfile and the workflows,
typically `go mod tidy -diff`, `go vet ./...`, `golangci-lint run`, `go test -race ./...` and `go build ./...` (per
`GOOS` the release ships, when the workflow builds several).

Fixes: `task lint:fix` / `task fmt` (golangci-lint's fixers and formatters) for lint and format issues, then by hand.
When a test fails only because a golden file (`testdata/*.golden`) holds output that a dependency changed (e.g. the
help text of a CLI library), regenerate the golden files (`task test:update`, or the project's `-update` flag), read
the diff to confirm the change comes from the dependency, and record it in the PR body. Never add `//nolint`, never
exclude a linter or path in `.golangci.yml`, and never skip a test.

## Update

Three steps, each with its own commit, following the procedure of Phase 3 in `../SKILL.md`.

### Go version

The `go` directive is the project's Go pin; this step moves it and every other Go version pin together.

1. **Find the target.** The latest stable Go release: the first entry with `"stable": true` of
   `https://go.dev/dl/?mode=json` (e.g. `go1.27.5` → `1.27.5`). For every `golang` image pin, check that the target
   has a tag in the pin's flavour (`https://hub.docker.com/v2/repositories/library/golang/tags/<version>-<flavour>`
   answers `200`). When a flavour lags behind, use the newest release that has a tag for every flavour
   (`https://go.dev/dl/?mode=json&include=all` lists them all). When that isn't newer than the current pins, skip this
   step.
2. **Decide per module:**
    - **Application:** the `go` directive moves to the target, keeping its precision (`go 1.27.4` → `go 1.27.5`,
      `go 1.27` → `go 1.28`): `go mod edit -go=<version>`. When the module has a `toolchain` line, set it to
      `go<target>` (`go mod edit -toolchain=go<target>`), or drop it (`-toolchain=none`) when it would equal the `go`
      directive.
    - **Library:** the `go` directive is the minimum Go version it asks of its users, so it stays. Only a `toolchain`
      line moves to the target.
    - **Hugo modules:** left alone.
3. **Move the other pins** to the target, keeping each one's flavour and precision: the `golang` images
   (`golang:1.27.4-trixie` → `golang:1.27.5-trixie`, `golang:1.27-alpine` → `golang:1.28-alpine`; the OS release in
   a flavour moves as in Phase 4 step 3, e.g. `golang:1.27.4-bookworm` → `golang:1.27.5-trixie`), `.go-version`,
   the `golang` line of `.tool-versions`, and `go-version` inputs with a single version (`1.27.4`, or `1.27.x` with the
   minor moved). A `go-version` matrix that tests several Go versions (typical for libraries) stays as it is: report
   the newer release instead. In a library, the pins may be newer than the `go` directive; that is fine.
4. **Rebuild** a tool service built from the Dockerfile (e.g. `go-builder` with `target: builder-download`):
   `task dc:build`, or `docker compose --profile '*' build --pull go-builder`.
5. **Tidy** every changed module (`task tidy`).
6. **Run the project checks** (see [Checks](#checks)). When golangci-lint fails because it was built with an older
   Go than the new `go` directive ("the Go language version … used to build golangci-lint is lower than the targeted
   Go version"), bump the golangci-lint image and its kept-in-step `version:` input to the latest release on the same
   major (see [Image rules](#image-rules-phase-4)) in this same step.
7. **Commit** `go.mod`, `go.sum`, `go.work`, the Dockerfiles, Compose files, workflows, `.go-version` and
   `.tool-versions` it changed. Commit message: `<type>(deps): Updated Go to <target>`.

PR body bullet: `Updated Go to <target>`.

### Go modules

For every module that isn't a Hugo module (in a workspace: every `use` directory):

1. **Update** the direct and indirect dependencies of the module's packages and tests to their latest minor and
   patch versions, without raising the `go` directive:

    ```bash
    go get -u -t ./... go@<the go directive as x.y.z>
    ```

   With `go@` and an exact version (`go 1.27.5` → `go@1.27.5`, `go 1.22` → `go@1.22.0`), `go get` picks, for each
   dependency, the newest version that still supports that Go version. A minor-only `go@1.22` would raise the
   directive to the latest `1.22.x` instead. When the directive's text changed (e.g. `go 1.22` → `go 1.22.0`), put it
   back with `go mod edit -go=<original>`; step 3 confirms it.

   Run it with a Go toolchain at least as new as the latest Go release: the project's `go-builder` once the Go
   version step moved it, otherwise a tier 4 `golang:<latest>-<flavour>` image with the project's mount and caches
   (see `code:executing-commands`). An older toolchain fails on every candidate that needs a newer Go
   ("requires go >= … (running go …; GOTOOLCHAIN=local)") instead of skipping it. Major versions are new module
   paths (`/v2`, `/v3`) and never move here; Phase 8 reports them.
2. **Tools:** `go get -u tool` when the module has `tool` directives. For a `tools.go`, `go get -u <import path>` for
   each tool it imports.
3. **Tidy:** `go mod tidy` (`task tidy`).
4. **Vendor:** `go mod vendor` when the module is vendored.
5. **Workspace:** `go work sync` in the workspace root when there is a `go.work`.
6. **Run the project checks** (see [Checks](#checks)). To hold back a culprit, set it back to its locked version
   (`go get <module>@<locked version>`, with the version from `git show HEAD:<dir>/go.mod`), then tidy again.
7. **Commit** `go.mod`, `go.sum`, `go.work.sum` and `vendor/` (when tracked). Commit message:
   `<type>(deps): Updated Go modules`.

PR body bullet: `Updated Go modules`.

### Hugo modules

For every Hugo module:

1. **Update** in the site directory: `hugo mod get -u`, through the project's Hugo service (in the template:
   `task dc:run:hugo -- mod get -u`; the `hugo` service already works in `docs/`) or its Hugo image.
2. **Tidy:** `hugo mod tidy` (`task docs:mod:tidy`).
3. **Check:** build the site (`task docs:build`, or `hugo --minify`). Discard the build output; only the module
   files are committed.
4. **Commit** the site's `go.mod` and `go.sum`. Commit message: `<type>(deps): Updated Hugo modules`.

PR body bullet: `Updated Hugo modules`.

## Image rules (Phase 4)

- **The `golang` images belong to the [Go version](#go-version) step.** Phase 4 leaves them out, so they never drift
  from `go.mod`.
- **golangci-lint** stays on the major its config declares (`version: "2"` in `.golangci.yml`): bump the image (e.g.
  `golangci/golangci-lint:v2.15.0-alpine`) and its kept-in-step `golangci-lint-action` `version:` input within that
  major, and report a newer major instead.
- **goreleaser** stays on the major its config declares (`version: 2` in `.goreleaser.yml`); a `version: '~> v2'`
  range in `goreleaser-action` is left as it is.

## Audit and outdated (Phase 8)

Per module (not the Hugo modules):

1. **Vulnerabilities:** `go run golang.org/x/vuln/cmd/govulncheck@latest ./...` (through `go-builder`). Summarize
   the findings: govulncheck only reports vulnerabilities in code the module calls, with the fixed version.
2. **Held back:** the minor and patch updates that are still open after the run:
   `go list -m -u -f '{{if and .Update (not .Indirect)}}{{.Path}} {{.Version}} → {{.Update.Version}}{{end}}' all`.
3. **Majors** of the direct dependencies (`go list -m -f '{{if not .Indirect}}{{.Path}}{{end}}' all`, without the
   module itself): for a path ending in `/vN`, ask the module proxy for `/v<N+1>`; for a path without a major suffix,
   for `/v2`; for `gopkg.in/<name>.vN`, for `.v<N+1>`:
   `curl -s https://proxy.golang.org/<path>/@v/list` (write every uppercase letter in the path as `!` plus its
   lowercase). A non-empty list means a new major exists; `https://proxy.golang.org/<path>/@latest` gives its latest
   version. Report them as suggestions; don't change any import paths.
4. **Go itself:** for a library, report when the `go` directive is behind the latest Go release (it stays as it is),
   and the `go-version` matrices that left out the newest release.

## Dependabot

`go.mod` → `gomod`, in the directory containing the file. That includes Hugo modules (e.g. `/docs` in the
template) and every module of a workspace.
