# Node package manager

The Node part of the `executing-commands` skill (`../SKILL.md`). Read it when the project has a `package.json`, in
any stack.

Projects can use npm, pnpm or yarn. Detect the package manager (`<pm>`) once, and use it for every frontend
command — never assume npm. Skills and commands that write `<pm>` refer to this reference.

## Detection

1. **`packageManager` in `package.json`** (`pnpm@10.x`, `yarn@4.x`, `npm@11.x`). This is authoritative, and
   corepack enforces it in images that ship corepack (e.g. the Specsnl PHP image that contains Node.js).
2. **The lockfile:**
    - `pnpm-lock.yaml` → pnpm
    - `yarn.lock` → yarn: berry (v2+) when there is a `.yarnrc.yml` or `__metadata` in `yarn.lock`, otherwise
      classic
    - `package-lock.json` / `npm-shrinkwrap.json` → npm
3. **No signal:** npm.

**Conflicting signals** (several lockfiles, or a lockfile that doesn't match `packageManager`): carry on with the
strongest signal — `packageManager` first; otherwise the package manager the CI workflows install with (`npm ci`,
`pnpm install`, `yarn install`, or the `cache:` value of `actions/setup-node`); otherwise the most recently changed
lockfile (`git log -1 --format=%cI -- <lockfile>`). The Taskfile's package manager namespace (`npm:*`, `pnpm:*`
or `yarn:*`) is no signal on its own here: when it doesn't match, the tasks are the stray part. Record the conflict
and the choice in the result, and suggest removing the stray lockfile.

**Bun** (`bun.lock` / `bun.lockb`, or `packageManager: bun@…`) is not supported yet: skip the frontend steps and
report that the project uses Bun.

## Where Node runs

In PHP projects, the PHP reference (`php.md`) decides: the `php` service when its image has Node.js. In other
projects, Node commands run in a `node` service when the Compose files have one (as in the Go template), otherwise in a
`node` image in tier 4 of `../SKILL.md`.

## Command map

| Intent               | npm            | pnpm                             | yarn classic                     | yarn berry                         |
|----------------------|----------------|----------------------------------|----------------------------------|------------------------------------|
| install (CI, frozen) | `npm ci`       | `pnpm install --frozen-lockfile` | `yarn install --frozen-lockfile` | `yarn install --immutable`         |
| in-range update      | `npm update`   | `pnpm update`                    | `yarn upgrade`                   | `yarn up -R '**'`                  |
| audit                | `npm audit`    | `pnpm audit`                     | `yarn audit`                     | `yarn npm audit --all --recursive` |
| outdated             | `npm outdated` | `pnpm outdated`                  | `yarn outdated`                  | none (only `upgrade-interactive`)  |
| run script           | `npm run <s>`  | `pnpm run <s>`                   | `yarn run <s>`                   | `yarn run <s>`                     |
| one-off binary       | `npx <bin>`    | `pnpm dlx <bin>`                 | `npx <bin>`                      | `yarn dlx <bin>`                   |

`yarn up -R '**'` re-resolves every dependency within its existing range without touching `package.json`; a
single `'*'` misses scoped packages.

## Taskfile interplay

The frontend tasks are named after the package manager they run: `npm:*` tasks run npm, and a pnpm or yarn project
has `pnpm:*` or `yarn:*` tasks instead. Skills and commands write them as `<pm>:*`.

1. Use the namespace that matches `<pm>` (e.g. `task pnpm:install`, `task yarn:script:build`).
2. When the Taskfile only has another manager's namespace (e.g. `npm:*` tasks in a pnpm project), don't use it — it
   would run the wrong package manager. Run the `<pm>` command through the Compose wrapper (tier 2 of `../SKILL.md`) instead, e.g.
   `task dc:run:php -- pnpm install --frozen-lockfile`, and suggest in the result that the tasks follow the
   project's package manager.
3. Without any package manager namespace, use the same tier 2 route.
