# Go

The Go part of the `executing-commands` skill (`../SKILL.md`). Read it when the project has a `go.mod`.

A Go project has a `go.mod` (and possibly a `go.work` with several modules).

## Specs Go template

Specs Go projects follow [`specsnl/specs-go-cli-template`](https://github.com/specsnl/specs-go-cli-template):

- The Taskfile flattens its `go` and `lint` taskfiles, so the tasks are `tidy`, `tidy:check`, `test`, `build`,
  `lint`, `lint:fix`, `fmt` and `checkall`, next to `dc:*`, `md:*` (`md:check`, `md:fix`), `release:*` (`check`,
  `dry-run`) and optionally `docs:*` and `image:*`.
- Every tool runs in a Compose service behind a profile: `go-builder` (profile `build`), `goreleaser` (`build`),
  `golangci-lint` and `hadolint` (`lint`), `node` (`markdown`) and `hugo` (`docs`). `volume-init` prepares the
  shared `cache` volume (`/cache/go-build`, `/cache/go-mod`, `/cache/golangci-lint`, `/cache/npm`).
- `task dc:run:<service> -- <command>` runs any command in a service; it runs `volume-init` first and passes the
  host user.

So a Go command without a task runs as `task dc:run:go-builder -- go <args>`.

## Service and image

- **Tier 3 service:** `go-builder`, or the service that builds or uses a `golang` image. Add its profile
  (`--profile build` in the template), run `volume-init` first when it exists, and keep the service's `GOCACHE` /
  `GOMODCACHE` environment.
- **A service built from the Dockerfile** (e.g. `go-builder` with `build.target: builder-download`): rebuild it after
  the Dockerfile's `golang` image or `go.mod` changed (`task dc:build`, or
  `docker compose --profile '*' build --pull go-builder`), otherwise the old toolchain keeps running.
- **Tier 4 image:** `golang:<version>-<flavour>`: the version from the `go` directive in `go.mod` (or a newer
  patch of it), the flavour the project uses elsewhere (e.g. `-trixie`), otherwise the Debian flavour of the latest
  stable image. Keep the Go caches in a named volume:

```shell
docker run --rm --user root --volume specs-go-cache:/cache busybox:<version> \
    sh -c "mkdir -p /cache/go-build /cache/go-mod && chown -R $(id -u):$(id -g) /cache"
docker run --rm \
    --volume "$PWD":/src --workdir /src \
    --user "$(id -u):$(id -g)" --env HOME=/tmp \
    --volume specs-go-cache:/cache --env GOCACHE=/cache/go-build --env GOMODCACHE=/cache/go-mod \
    golang:<version>-<flavour> go <args>
```

## Toolchain

The official `golang` images set `GOTOOLCHAIN=local`: a `go` directive newer than the image's Go fails with
"go.mod requires go >= …". Don't work around that by switching `GOTOOLCHAIN` for project commands; run the command
in an image that is at least the `go` directive, and report that the project's pinned image lags behind `go.mod`.
Tools that pin their own Go (e.g. the `goreleaser` service) may set `GOTOOLCHAIN=auto` themselves; leave that as
the project has it.
