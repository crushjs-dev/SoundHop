#!/bin/zsh
# Publishes an update: ./release.sh 1.1 "What changed"
set -euo pipefail
cd "${0:A:h}"

version="${1:?Usage: ./release.sh VERSION [NOTES]}"
notes="${2:-SoundHop $version}"
[[ "$version" =~ '^[0-9]+(\.[0-9]+)*$' ]] || { echo "Version must look like 1.1"; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "Commit your changes first."; exit 1; }
if git rev-parse -q --verify "refs/tags/v$version" >/dev/null; then echo "v$version already exists."; exit 1; fi

echo "$version" > VERSION
./build.sh
ditto -c -k --keepParent build/SoundHop.app build/SoundHop.zip
if [[ -n "$(git status --porcelain)" ]]; then
    git add VERSION
    git commit -m "Release $version"
fi
git tag "v$version"
git push origin HEAD "v$version"
gh release create "v$version" build/SoundHop.zip --verify-tag --title "SoundHop $version" --notes "$notes"
