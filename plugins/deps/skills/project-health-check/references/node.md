# Node layer

The Node part of the `project-health-check` skill (`../SKILL.md`). It applies when the repository tracks a
`package.json` that isn't a vendored, prebuilt bundle, in any stack. Detect `<pm>` (npm, pnpm or yarn) as described
in the Node reference of `code:executing-commands`, and use its column of the command map. A Bun project skips this
layer and says so in the report.

## Manifests

`package.json` and the lock file of `<pm>`.

## Platform

`engines.node`, `.nvmrc` / `.node-version`, and the runtime `node --version`. Note `<pm>` and its version
(`packageManager`). The main frontend framework (`vue`, `react`, `svelte`, …) and build tool (`vite`, `webpack`, …)
with their locked versions.

## Lock file sync

The frozen install fails on an out-of-sync lock file. Without an install, compare the direct dependencies of
`package.json` with the lock file.

## Install

When `node_modules/` is missing, run `<pm>`'s frozen install ("install (CI, frozen)" in the command map).

## Security audit

`<pm>`'s audit from the command map (`npm audit`, `pnpm audit`, `yarn audit`, or `yarn npm audit --all --recursive`
for yarn berry). Add `--json` when the output needs parsing.

- **Why:** `npm explain`, `pnpm why`, `yarn why`.
- **Inside the constraints:** a fixed version that the range in `package.json` allows.

## Minor and patch updates

`<pm>`'s outdated (`npm outdated --json`, `pnpm outdated --format json`, `yarn outdated --json`) for the direct
dependencies. Keep only the updates within the current major; the others are major candidates. Note the packages whose
constraint excludes the newer minor (an exact pin or `~`).

**Yarn berry** has no non-interactive `outdated`. Compare each direct dependency's locked version
(`yarn info <pkg> --json`, or the lock file) with the registry: `npm view <pkg> versions --json` and
`npm view <pkg> dist-tags.latest`. Use the same registry comparison whenever `<pm>`'s outdated can't run.

## Major candidates

The direct dependencies from the outdated list (or the registry comparison) whose latest version is a new major. The
npm registry names each package's source repository (`npm view <pkg> repository.url`), for the version path.

Families that release together: e.g. `@vitejs/*` + `vite`, `eslint` + its plugins and configs, `@vue/*` + `vue`.

## Usage footprint

`import` / `require` statements, the Vite / PostCSS / ESLint / TypeScript config, and the scripts in `package.json`.
Codemods: the official codemods of the package, when it publishes them.

## Compatibility

- Check the target's `peerDependencies` and the peer dependencies other packages declare on it:
  `npm view <pkg>@<N> peerDependencies engines --json`, plus `npm explain <pkg>` / `npm ls <pkg>`, `pnpm why <pkg>`
  or `yarn why <pkg>` for the packages that depend on it.
- Compare the target's `engines.node` with the project's Node version from Phase 0.
- Confirm the resolution without writing to the project:

| `<pm>`       | Where          | Command                                                | Peer conflicts show up as                                           |
|--------------|----------------|--------------------------------------------------------|---------------------------------------------------------------------|
| npm          | the project    | `npm install <pkg>@^<N> --dry-run`                     | `npm warn ERESOLVE overriding peer dependency` (the exit code is 0) |
| pnpm         | a scratch copy | `pnpm add <pkg>@^<N> --lockfile-only --ignore-scripts` | unmet peer warnings; `pnpm peers check` on recent pnpm versions     |
| yarn berry   | a scratch copy | `yarn add <pkg>@^<N> --mode=update-lockfile`           | `YN0060`; `yarn explain peer-requirements` marks them with `✘`      |
| yarn classic | a scratch copy | `yarn add <pkg>@^<N> --ignore-scripts`                 | `warning … has incorrect peer dependency`                           |

pnpm and yarn have no dry-run: these commands rewrite `package.json` and the lock file, so run them in a scratch copy
outside the project, never in the project itself. The scratch copy holds `package.json`, the lock file and the package
manager config (`.npmrc`, `.yarnrc.yml`, `.yarn/releases/`), and is removed afterwards. Never print the contents of
`.npmrc` (it may hold registry tokens).

## Blockers

npm's `deprecated` field (`npm view <pkg> deprecated`).

## Language and framework majors

Don't analyse a Node major or the main frontend framework in depth: recommend a dedicated upgrade in the next steps.

## Reduction

- **Unused:** `knip` or `depcheck` as a one-off binary (`npx`, `pnpm dlx` or `yarn dlx`, as in the command map).
- **Built-ins:** e.g. `lodash` helpers that have a native equivalent, `axios` where `fetch` is enough, `moment` where
  `Intl` / `Temporal` or a lighter library would do.

## End-of-life products

`nodejs`.
