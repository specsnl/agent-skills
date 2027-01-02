#!/usr/bin/env bash
# Render a template at a commit and store the result as a commit in the project's object store.
# Prints the id of that commit. Touches no branch, index or checked-out file of the project.
#
# usage: commit-render.sh <project> <template-clone> <template-commit> <values.json> <render-dir> [<parent>]
set -euo pipefail

if [ $# -lt 5 ]; then
    sed -n '5s/^# //p' "$0" >&2
    exit 2
fi

project=$1 template=$2 commit=$3 values=$4 render=$5 parent=${6:-}

if [ -e "$render" ]; then
    echo "$render already exists: pass a new directory" >&2
    exit 2
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# A clone and not `git archive`, which leaves out the files marked export-ignore.
git clone --quiet --no-checkout "$template" "$work/template"
git -C "$work/template" checkout --quiet --detach "$commit"

specs use "$work/template" "$render" \
    --values "$values" --use-defaults --no-hooks --non-interactive </dev/null >&2

git_dir=$(git -C "$project" rev-parse --absolute-git-dir)
export GIT_INDEX_FILE="$work/index"

# --force: the render's own .gitignore must not hide files the template ships.
git --git-dir="$git_dir" --work-tree="$render" add --all --force .
tree=$(git --git-dir="$git_dir" write-tree)
git --git-dir="$git_dir" commit-tree "$tree" ${parent:+-p "$parent"} -m "Render of the template at $commit"
