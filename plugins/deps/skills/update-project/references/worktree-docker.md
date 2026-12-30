# Worktree runs: isolate the Docker environment

Only for a run in a worktree (Phase 1 step 5) of a project with Compose files. Compose names its containers,
networks, named volumes and built images after the *Compose project*. That name defaults to the directory name,
which differs per worktree, but a project can pin it (a top-level `name:` in a Compose file, or
`COMPOSE_PROJECT_NAME` in the environment or in the `.env`). With a pinned name the worktree drives the **same**
stack as the main checkout: a first `task up` that runs a one-time setup (e.g. `migrate:fresh`) or Phase 4's
`task reset` (which may run `down --volumes`) would wipe the user's local database, and `task build` would replace
their locally built images. So before Phase 2 step 2 of
`../SKILL.md`, which starts the project:

1. Give the worktree its own project name, whatever it resolves to now. A fresh worktree has no `.env` (git doesn't
carry untracked files over), so a name pinned there only shows up once `task up` has created the file, and by then
the one-time setup has run against that name. Read the main checkout's name
(`docker compose config --format json | jq -r .name` there, with the `-f` files the Taskfile passes, if any) and
export `COMPOSE_PROJECT_NAME=<name>-vendor-updates` for every command in the worktree: an exported value wins over
a `.env` and over a top-level `name:`. When the worktree has or gets a `.env` that pins the name, replace the value
there too (never edit the main checkout's `.env`).
2. Check that it took effect: the same command in the worktree prints the new name, and the Taskfile doesn't pass
its own `-p` / `--project-name` or set `COMPOSE_PROJECT_NAME` itself. Empty output or a failing command (e.g. a
required `.env` that doesn't exist yet) proves nothing: create the `.env` from the project's template without
starting anything (e.g. copy `.env.example`), set the name in it and check again. Count the name as unchanged when
that still prints no name. When the worktree's stack later fails to start because the main stack holds the published
ports, handle it as an environment that can't be prepared (Phase 2 of `../SKILL.md`).
3. Compare the volumes: a volume with an explicit `name:` keeps that name under every project name. Run
`docker compose config --format json | jq -r '.volumes // {} | .[] | select(.external != true) | .name'` in both
checkouts; a name that both print is shared. Leave it shared when it only holds cache data (see Phase 2 of `../SKILL.md`). Otherwise,
when that volume already exists (`docker volume inspect <volume>`), it holds the user's data: follow the rule of
step 4 for a stack that belongs to the main checkout.
4. When the name can't be changed, check whether the shared project already has resources:
`docker compose ps --all --quiet` and
`docker volume ls --quiet --filter label=com.docker.compose.project=<name>`. When either prints anything, the stack
belongs to the main checkout. Run no Compose command against it from the worktree: no `up`, `build`, `run`, `exec`,
`down` or reset, and no task that wraps one. `exec` runs in the main checkout's containers, whose bind mounts point
at the main checkout, so an update would change the user's files instead of the worktree's. Treat it as an
environment that can't be prepared (Phase 2 of `../SKILL.md`), and run the steps that remain through a route of
`code:executing-commands` that doesn't use Compose (its plain `docker run`, which mounts the worktree). Skip a step
that has no such route, and record why. When both print nothing, continue, and record that the run used the main
checkout's Compose project.
5. At the end of the run, before removing the worktree, take down the stack this run started, from the worktree
(`task down`, or `docker compose down`). A run that started nothing (steps 3 and 4) takes nothing down: under the shared
name that command would stop and remove the main checkout's containers. Add `--volumes` only when the worktree had
its own project name and shared no volume name (step 3): only then were all of those volumes created by this run.
Read a `down` task first, and use `docker compose down` instead when it removes volumes that this run may not
remove. In the PR body, mention that locally built images may have been replaced when the run shared the project
name, or when a service with a `build:` sets an explicit `image:` (that tag doesn't depend on the project name).
