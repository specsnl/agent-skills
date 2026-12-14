# Go layer

The Go part of the `project-health-check` skill (`../SKILL.md`). It applies when the repository tracks a `go.mod`;
analyse every module (in a workspace: every `use` directory), but not the Hugo modules (a `go.mod` in a Hugo site, see
the Go layer of `deps:update-project`). Run every command through `code:executing-commands` and its Go reference: in
Specs projects `task dc:run:go-builder -- go <args>`.

## Manifests

`go.mod` and `go.sum` of every module, plus `go.work` and `go.work.sum`.

## Platform

The `go` and `toolchain` directives of each module, the Go version pins outside `go.mod` (`golang` images,
`.go-version`, the `go-version` inputs of `actions/setup-go`) and the runtime `go version` the commands run in. Note
when they disagree, and whether each module is an application or a library (as the Go layer of `deps:update-project`
decides).

## Lock file sync

`go mod tidy -diff` prints the changes `go mod tidy` would make, without writing anything: missing or unused
requirements and missing `go.sum` entries. `go mod verify` checks the downloaded modules against `go.sum`.

## Install

`go mod download`. A vendored module (a tracked `vendor/modules.txt`) needs no download.

## Security audit

`go run golang.org/x/vuln/cmd/govulncheck@latest ./...` in each module. By default it reports only the
vulnerabilities in code the module actually calls; add `-show verbose` to also list the ones in imported packages
and required modules that aren't called, and `-format json` when the output needs parsing.

- **Why:** `go mod why -m <module>` (the import chain), `go mod graph | grep ' <module>@'` (which modules require it).
- **Inside the constraints:** Go has no version ranges: a fixed version on the same major is "inside", because
  `/deps:update-project` moves every dependency to its latest minor and patch. It is not inside when the fixed
  version needs a newer Go than the `go` directive of a library (see the Go version policy of `deps:update-project`),
  or when the fix only exists on a new major (a new module path).

## Minor and patch updates

```bash
go list -m -u -f '{{if and .Update (not .Indirect) (not .Main)}}{{.Path}} {{.Version}} → {{.Update.Version}}{{end}}' all
```

Leave out `+incompatible` versions as a separate note: they are pre-modules majors and don't follow the module rules.

## Major candidates

For each direct dependency (`go list -m -f '{{if and (not .Indirect) (not .Main)}}{{.Path}}{{end}}' all`), ask the
module proxy whether the next major exists: for a path ending in `/vN`, `/v<N+1>`; for a path without a major suffix,
`/v2`; for `gopkg.in/<name>.vN`, `.v<N+1>`. `curl -s https://proxy.golang.org/<path>/@v/list` (write every uppercase
letter in the path as `!` plus its lowercase); a non-empty list means the major exists, and
`https://proxy.golang.org/<path>/@latest` gives its latest version. Keep asking for `/v<N+2>`, … until the list is
empty, for the version path.

The module path names the source repository for most modules (`github.com/<owner>/<repo>`). For a vanity path (e.g.
`go.uber.org/zap`), the `go-import` meta tag of `https://<path>?go-get=1` names it.

Families that release together: e.g. the `golang.org/x/*` modules, `go.opentelemetry.io/otel/*`, `k8s.io/*`, the
`github.com/aws/aws-sdk-go-v2/*` service modules.

## Usage footprint

`import` statements of the module path and its packages (`git grep -n '"<path>'` in tracked `.go` files), plus
`go:generate` lines and the `tool` directives or `tools.go`. A new major is a new import path, so every importing file
changes. Codemods: `gopls` renames, `gofmt -r`, or the module's own migration tool when it publishes one (e.g.
`gomajor` rewrites the import paths of a major bump).

## Compatibility

- **The target's Go requirement:** its `go.mod` from the module proxy
  (`https://proxy.golang.org/<path>/@v/<version>.mod`): its `go` directive against the module's `go` directive (a
  library that would have to raise it is a blocker) and its own requirements against the module's.
- **A resolution that writes nothing to the project:** in a scratch copy outside the project (`go.mod`, `go.sum`,
  `go.work` when there is one), `go get <path>/v<N>@latest`, then compare the copy's `go.mod` with the original: the
  raised `go` directive and the other modules it moved along. Remove the copy afterwards.
- **Shared dependencies:** the modules that also require the current major (`go mod graph | grep ' <path>@'`) keep
  it in the build next to the new one. That is allowed in Go, but two majors of the same library in one binary is
  worth reporting (state is not shared between them).

## Blockers

The `Deprecated` field of `go list -m -u -json <module>` (a `// Deprecated:` comment in the module's `go.mod`), a
`Retracted` current version, and whether the source repository is archived
(`gh api repos/<owner>/<repo> --jq .archived`).

## Language and framework majors

Don't analyse a Go version upgrade in depth. For applications, `/deps:update-project` moves the Go version (its Go
version step); for libraries, recommend raising the `go` directive in a dedicated change, after checking what the
newest minimum Go of the dependencies is.

## Reduction

- **Unused:** `go mod tidy -diff` lists the requirements nothing imports; `go mod why -m <module>` prints "(main
  module does not need module …)" for a module only kept by a stale requirement. Watch for packages only used behind
  build tags or in `go:generate` and `tool` directives.
- **Built-ins:** e.g. `github.com/pkg/errors` (`errors` and `fmt.Errorf` with `%w`), `golang.org/x/exp/slices` and
  `golang.org/x/exp/maps` (the `slices` and `maps` packages), `io/ioutil` helpers, a logging library where `log/slog`
  is enough, small HTTP routers where `net/http`'s method and path patterns (Go 1.22+) do the job.

## End-of-life products

`go`.
