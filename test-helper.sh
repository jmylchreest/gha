#!/usr/bin/env bash
set -euo pipefail
script="$(cd "$(dirname "$0")" && pwd)/git-version.sh"
repo=$(mktemp -d)
trap 'rm -rf "$repo"' EXIT
git init -q "$repo"
commit() {
  git -C "$repo" -c user.name=Test -c user.email=test@example.org -c commit.gpgsign=false commit --allow-empty -qm test
}
tag() { git -C "$repo" -c tag.gpgsign=false tag "$1"; }
source "$script"
before=$PWD
version=unchanged
commit
[[ $(arch_pkgver "$repo") == 0.0.1dev1 ]]
tag v0.0.6
tag v99.1.0
[[ $(arch_pkgver "$repo") == 0.0.6 ]]
[[ $("$script" --format tag "$repo") == v0.0.6 ]]
commit
tag v0.0.7-rc.1
[[ $("$script" --format arch "$repo") == 0.0.7dev1 ]]
[[ $(git_version --format core "$repo") == 0.0.7 ]]
[[ $(git_version "$repo") == "0.0.7-dev.1+$(git -C "$repo" rev-parse --short=7 HEAD)" ]]
[[ $(git_version --ref v0.0.7-rc.1 "$repo") == 0.0.7-rc.1 ]]
tag release/2.1.3
[[ $(arch_pkgver --prefix release/ "$repo") == 2.1.3 ]]
[[ $(git_version --regex 'release/[0-9.]+' "$repo") == 2.1.3 ]]
[[ $PWD == "$before" && $version == unchanged ]]
if "$script" --ref v0.0.6 "$repo"; then exit 1; fi
if "$script" --format invalid "$repo"; then exit 1; fi
git clone -q --depth=1 "file://$repo" "$repo/shallow"
if arch_pkgver "$repo/shallow"; then exit 1; fi
echo 'Helper checks passed'
