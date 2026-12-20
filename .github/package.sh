#!/usr/bin/env bash
set -euo pipefail

tag=${1:?expected a version tag}
version=$(sed -nE 's/^[[:space:]]*\.version = "([^"]+)",$/\1/p' build.zig.zon)
if [[ -z "$version" || "$tag" != "v$version" ]]; then
    echo "Tag $tag does not match package version $version" >&2
    exit 1
fi
if [[ "$(git rev-parse --verify "refs/tags/$tag^{commit}")" != "$(git rev-parse HEAD)" ]]; then
    echo "Tag $tag does not point to the checked-out commit" >&2
    exit 1
fi

name="prime-zig-$tag"
out=zig-out/release
mkdir -p "$out"
git tag --list "$tag" --format='%(contents)' > "$out/notes.md"
test -s "$out/notes.md"
git archive --format=tar.gz --prefix="$name/" -o "$out/$name.tar.gz" HEAD -- \
    build.zig build.zig.zon src include web scripts examples docs LICENSE README.md
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
tar -xzf "$out/$name.tar.gz" -C "$tmp"
(
    cd "$tmp/$name"
    zig build test -j1
    zig build c-lib test-c -j1
    zig build wasm -j1
    node web/test.mjs
    zig build site -j1
    test -s zig-out/site/api/main.wasm
)

zig build docs -j1
for asset in index.html main.js main.wasm sources.tar; do
    test -s "zig-out/docs/$asset"
done
tar -czf "$out/$name-docs.tar.gz" -C zig-out docs
cd "$out"
sha256sum "$name.tar.gz" "$name-docs.tar.gz" > SHA256SUMS
sha256sum --check SHA256SUMS
