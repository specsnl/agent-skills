#!/usr/bin/env bash
# PostToolUse hook: after a `git push` to a branch with an open PR, remind Claude to refresh the PR
# description. Never blocks the tool call and never edits the PR itself.
#
# A push doesn't have to come from the session's directory (`cd <worktree> && git push`, `git -C <dir> push`),
# and it can push another branch than the one checked out, or to a remote that isn't GitHub. So the branch and
# the remote come from git's own push output when there is any, and the directory from the command.

command -v jq >/dev/null 2>&1 || exit 0
command -v gh >/dev/null 2>&1 || exit 0

input=$(cat)
cmd=$(jq -r '.tool_input.command // empty' <<<"$input")
cwd=$(jq -r '.cwd // empty' <<<"$input")
out=$(jq -r '.tool_response
    | if type == "object" then "\(.stdout // "")\n\(.stderr // "")" elif type == "string" then . else "" end' \
    <<<"$input")

push_re='(^|[;&|([:space:]])git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+push([[:space:]]|$)'
[[ $cmd =~ $push_re ]] || exit 0
push=${BASH_REMATCH[0]}
before=${cmd%%"$push"*}

# The directory the push ran in: `git -C <dir>`, else the last `cd <dir>` before it, else the session's.
# Empty when the command names a directory that can't be known here (a variable, a command substitution).
dash_c_re='[[:space:]]-C[[:space:]]+([^[:space:]]+)'
cd_re='(^|.*[;&|([:space:]])cd[[:space:]]+("[^"]*"|'\''[^'\'']*'\''|[^;&|[:space:]]+)'
if [[ $push =~ $dash_c_re ]]; then
    dir=${BASH_REMATCH[1]}
elif [[ $before =~ $cd_re ]]; then
    dir=${BASH_REMATCH[2]}
else
    dir=.
fi
dir=${dir#[\"\']}
dir=${dir%[\"\']}
case $dir in
    *'$'* | *'`'* | -) dir= ;;
    '~') dir=$HOME ;;
    '~/'*) dir=$HOME/${dir#'~/'} ;;
esac
case $dir in
    '' | /*) ;;
    *) dir=${cwd:-$PWD}/$dir ;;
esac
[ -n "$dir" ] && dir=$(cd "$dir" 2>/dev/null && pwd)

# What git reported: "To <url>" and one line per ref. Rejected refs, tags and deletions don't count.
url=$(sed -nE 's/^To[[:space:]]+([^[:space:]]+)[[:space:]]*$/\1/p' <<<"$out" | head -n 1)
ref_re='^[[:space:]]*([+*][[:space:]]+)?([0-9a-f]+\.\.\.?[0-9a-f]+|\[new branch\])[[:space:]]+[^[:space:]]+[[:space:]]+->[[:space:]]+([^[:space:]]+).*$'
branches=$(sed -nE "s/$ref_re/\3/p" <<<"$out" | sed 's|^refs/heads/||' | sort -u | head -n 5)

if [ -n "$url" ]; then
    [ -n "$branches" ] || exit 0
    # Look the PR up from a checkout that has this remote. Without one, the push went somewhere else.
    checkout=
    for candidate in "$dir" "$cwd"; do
        [ -n "$candidate" ] || continue
        if git -C "$candidate" remote -v 2>/dev/null | awk '{ print $2 }' | grep -Fxq -- "$url"; then
            checkout=$candidate
            break
        fi
    done
    [ -n "$checkout" ] || exit 0
    cd "$checkout" 2>/dev/null || exit 0
    prs=$(while IFS= read -r branch; do
        gh pr list --head "$branch" --state open --limit 1 --json number,headRefName \
            --jq '.[] | "#\(.number) (branch \(.headRefName))"' 2>/dev/null
    done <<<"$branches")
elif grep -q 'Everything up-to-date' <<<"$out"; then
    exit 0
else
    # No push output to read (quiet, or piped through a filter): the branch checked out where the push ran.
    [ -n "$dir" ] || exit 0
    cd "$dir" 2>/dev/null || exit 0
    prs=$(gh pr view --json number,state,headRefName \
        --jq 'select(.state == "OPEN") | "#\(.number) (branch \(.headRefName))"' 2>/dev/null)
fi
[ -n "$prs" ] || exit 0

# update-pr works on the branch that is checked out, so say where that is when it isn't the session's directory.
branch=${prs#*(branch }
branch=${branch%%)*}
home=$(git worktree list --porcelain 2>/dev/null | awk -v ref="refs/heads/$branch" '
    $1 == "worktree" { path = substr($0, 10) }
    $1 == "branch" && $2 == ref { print path; exit }')
where=
[ -n "$home" ] && [ "$home" != "$(git -C "${cwd:-.}" rev-parse --show-toplevel 2>/dev/null)" ] &&
    where=" That branch is checked out in $home: run it there."

jq -n --arg prs "$(paste -s -d, - <<<"$prs" | sed 's/,/, /g')" --arg where "$where" '{
    hookSpecificOutput: {
        hookEventName: "PostToolUse",
        additionalContext: ("Open PR for the pushed commits: " + $prs + ". Run the github:update-pr skill for it so its title and description match the pushed commits." + $where)
    }
}'
