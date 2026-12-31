# Node layer

The Node part of the `update-project` skill (`../SKILL.md`). It applies when the repository tracks a
`package.json` that isn't a vendored, prebuilt bundle (see Phase 6 of `../SKILL.md`), in a PHP, Go or Node project.
Run every command through `code:executing-commands`; Node commands run where it says Node lives (the `php` service
in Specs PHP projects, a `node` service, or a `node` image).

## Detect

The Node package manager (`<pm>`: npm, pnpm or yarn), detected as described in the Node reference
(`references/node.md`) of `code:executing-commands` (`packageManager` first, then the lock file). Record any conflicting signals and the
choice. A Bun project skips this layer (the package manager version, the dependencies and the audit) and says so in
the report.

## Specs conventions

The Specs Taskfile has a namespace named after the package manager (`npm:*`, `pnpm:*` or `yarn:*`). Note whether
`<pm>:update`, `<pm>:corepack:update`, `<pm>:script:build` and `<pm>:cmd:audit` exist. When the Taskfile only has
another manager's namespace, run the `<pm>` command through `code:executing-commands` instead.

## Command reference

| Action                       | Specs template task         | Other projects                                                  |
|------------------------------|-----------------------------|-----------------------------------------------------------------|
| Install from the lock file   | `task <pm>:install`         | `<pm>`'s frozen install (e.g. `pnpm install --frozen-lockfile`) |
| Update the package manager   | `task <pm>:corepack:update` | `corepack up`                                                   |
| Update frontend dependencies | `task <pm>:update`          | `<pm>`'s in-range update (e.g. `pnpm update`)                   |
| Build frontend assets        | `task <pm>:script:build`    | `<pm> run build`, when `package.json` defines a `build` script  |
| Frontend audit               | `task <pm>:cmd:audit`       | `<pm>`'s audit (e.g. `pnpm audit`)                              |

`code:executing-commands` has the `<pm>` command for each intent.

## Credentials

None. A registry that needs a token is configured in the project's `.npmrc` / `.yarnrc.yml`; never print those files.
When an install or update fails on authentication, isolate the step and record it.

## Install from the lock files

`<pm>`'s frozen install (e.g. `npm ci`, `pnpm install --frozen-lockfile`).

## Checks

Neither step runs the project checks; the dependencies step builds the assets instead. There is no hold-back
command: when the update or the build fails, isolate the step (see Failure handling in `../SKILL.md`).

## Update

Two steps, each with its own commit, following the procedure of Phase 3 in `../SKILL.md` (see [Checks](#checks)).

### Package manager version

1. Update the package manager version with `corepack up`, which handles npm, pnpm and yarn alike:
    - When the Taskfile has a `<pm>:corepack:update` task: `task <pm>:corepack:update`.
    - Otherwise, only when `package.json` pins its package manager in the `packageManager` field: run `corepack up`
      through `code:executing-commands`. Projects that do not pin a package manager skip this step.
2. Commit separately if there are any changes. Commit message: `<type>(deps): Updated <pm> version` (e.g.
   `chore(deps): Updated pnpm version`).
3. If there are no changes, skip the commit step and move on.

PR body bullet: `Updated <pm> version`.

### Dependencies

1. Update the frontend dependencies with `<pm>`'s in-range update (e.g. `pnpm update`): `task <pm>:update` in Specs
   projects, otherwise the `<pm>` command through `code:executing-commands`.
2. Set the Playwright image to the version of the library (see [Playwright](#playwright)).
3. Build assets: `task <pm>:script:build` in Specs projects, otherwise `<pm> run build` when `package.json` defines a
   `build` script. Skip this step when there is no build script.
4. Check git status for all changed files. Stage only files directly related to the frontend update (e.g., the lock
   file of `<pm>`, `node_modules/` when it is tracked, built assets, the files with the Playwright image) and commit.
   Commit message: `<type>(deps): Updated <pm> dependencies` (e.g. `chore(deps): Updated pnpm dependencies`). For any
   remaining unrelated changed files, commit them separately with a descriptive message. A new lock file of another
   package manager (e.g. a `package-lock.json` next to `pnpm-lock.yaml`) means the wrong manager ran: discard it
   instead of committing it.
5. If there are no changes, skip the commit step and move on.

PR body bullet: `Updated <pm> dependencies`.

### Playwright

The browsers in the `mcr.microsoft.com/playwright` image only work with the same version of the npm package. When the
project uses both, the image follows the package, in the same commit, with or without a "Keep in step with …" comment:

- Set every reference to the image (Compose files, Dockerfiles, Taskfiles, workflows) to the version of
  `@playwright/test` (or `playwright`) in the lock file: `1.66.1` → `v1.66.1-noble`. The range in `package.json` is
  not the version. Do this also when the package didn't move but the two already differ, even when the image goes down.
- A Dependabot `ignore` entry for the image doesn't stop this: it is usually there because Dependabot can't move the
  two together. It does hold the OS release in the tag, which otherwise moves as in Phase 4 step 3.
- In a Docker image project that builds on the Playwright image it is the other way around: the package follows the
  image ("Packages paired with a base image" in the [Docker image](docker-image.md#build-context-manifests-phase-3)
  layer).
- When that version has no published image, set the package to the newest version that has one, and record it.

## Image rules (Phase 4)

The Playwright image belongs to the [Dependencies](#dependencies) step when the project uses the npm package; Phase 4
leaves it out. A `node` image (e.g. the Go template's `node` service) is bumped by Phase 4 like any other image,
keeping its flavour (e.g. `-slim`; the OS release in it moves, as Phase 4 step 3 says). Move it to the newest
**LTS** major at most, never to a Current (odd) major: endoflife.date lists which majors are LTS
(`https://endoflife.date/api/v1/products/nodejs/`). When the project pins a Node major elsewhere (`.nvmrc`,
`.node-version`, `engines.node`, `node-version` in the workflows), keep the image on that major and report the newer
LTS major instead.

## Audit and outdated (Phase 8)

Run `<pm>`'s audit (`task <pm>:cmd:audit` in Specs projects, otherwise e.g. `pnpm audit` or
`yarn npm audit --all --recursive`) and summarize the results.

## Dependabot

`package.json` → `npm`, in the directory containing the file. Dependabot's `npm` ecosystem covers npm, yarn **and**
pnpm, so do not add or "fix" a separate entry for the detected package manager. Bun has its own `bun` ecosystem.
