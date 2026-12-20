#!/usr/bin/env bash
# The matrix already checks HEAD. Check intermediate revisions on Linux
# as well, including when a single push contains multiple commits.
set -euo pipefail

base=$BASE_SHA
if [[ -z "$base" || "$base" == 0000000000000000000000000000000000000000 ]] ||
    ! git cat-file -e "$base^{commit}" 2>/dev/null; then
    # New branches and force pushes may not have a reachable previous tip.
    base="refs/remotes/origin/$DEFAULT_BRANCH"
fi

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
git rev-list --reverse --fixed-strings --invert-grep --grep='[skip ci]' "$base..HEAD" > "$tmp/commits"
head=$(git rev-parse HEAD)
while read -r sha; do
    [[ "$sha" != "$head" ]] || continue
    echo "::group::Check $sha"
    mkdir "$tmp/$sha"
    git archive "$sha" | tar -x -C "$tmp/$sha"
    (
        cd "$tmp/$sha"
        zig fmt --check .
        zig build test -j1
    )
    echo "::endgroup::"
done < "$tmp/commits"
