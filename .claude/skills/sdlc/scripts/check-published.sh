#!/bin/bash
# Confirms a main commit was published: for each image, :<sha8> exists and is
# multi-arch (amd64 + arm64). For the head of origin/main, :latest must also
# point at the same index; for an older commit :latest has moved on, so it
# isn't compared. A commit no images were built for (no image input changed)
# has no image, which is reported, not failed.
# Reads the registry only; pulls nothing.
# Usage: check-published.sh [commit]   (default: origin/main)
set -euo pipefail

commit="${1:-origin/main}"
sha8="$(git rev-parse --short=8 "$commit")"
full="$(git rev-parse "$commit")"
# Built if a CI run for it published (its publish jobs weren't skipped), or,
# before ci.yml, if the old "Docker Build and Push" workflow ran for it.
built=false
while read -r id name; do
  case "$name" in
    "Docker Build and Push") built=true ;;
    CI)
      if [ "$(gh run view "$id" --json jobs \
        --jq '[.jobs[] | select(.name | startswith("publish")) | .conclusion] | any(. != "skipped")')" = true ]; then
        built=true
      fi ;;
  esac
done < <(gh run list --commit "$full" --json databaseId,workflowName --jq '.[] | "\(.databaseId) \(.workflowName)"')
if ! "$built"; then
  echo "skip: no images were built for ${sha8} (no image input changed), so there is nothing to check"
  exit 0
fi
is_head=false
[ "$full" = "$(git rev-parse origin/main)" ] && is_head=true
owner="$(gh repo view --json owner --jq '.owner.login' | tr '[:upper:]' '[:lower:]')"
status=0

for image in gcp aws; do
  ref="ghcr.io/${owner}/${image}-devops-image"
  if ! tagged="$(docker buildx imagetools inspect "${ref}:${sha8}" --format '{{.Manifest.Digest}}' 2>/dev/null)"; then
    echo "FAIL ${image}: ${ref}:${sha8} not found"
    status=1
    continue
  fi
  platforms="$(docker buildx imagetools inspect "${ref}:${sha8}" --raw |
    jq -r '[.manifests[] | select(.platform.os == "linux") | .platform.architecture] | sort | join(",")')"
  if [ "$platforms" != "amd64,arm64" ]; then
    echo "FAIL ${image}: platforms are '${platforms}', expected amd64,arm64"
    status=1
    continue
  fi
  if ! "$is_head"; then
    echo "ok   ${image}: :${sha8} = ${tagged} (${platforms}); older commit, :latest not compared"
    continue
  fi
  latest="$(docker buildx imagetools inspect "${ref}:latest" --format '{{.Manifest.Digest}}')"
  if [ "$tagged" != "$latest" ]; then
    echo "FAIL ${image}: :latest (${latest}) is not :${sha8} (${tagged})"
    status=1
  else
    echo "ok   ${image}: :latest = :${sha8} = ${tagged} (${platforms})"
  fi
done

exit "$status"
