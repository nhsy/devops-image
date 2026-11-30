#!/bin/bash
# Start a shell in a devops image with the current folder mounted at /work.
# Usage: docker-start.sh [image]   (default: ghcr.io/nhsy/gcp-devops-image:latest)
#
# Logins and settings (.config, .ssh, .aws, .terraformrc) are kept per project
# outside the project folder, so they can't be committed by accident:
#   ${XDG_STATE_HOME:-~/.local/state}/devops-image/<folder>-<checksum of path>/
# Delete that folder to reset a project. Update the image with `docker pull`.
set -euo pipefail

IMAGE="${1:-ghcr.io/nhsy/gcp-devops-image:latest}"
PROJECT="$(basename "$PWD")"
# cksum is POSIX (works on macOS too); it keeps two folders with the same name apart.
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/devops-image/${PROJECT}-$(printf '%s' "$PWD" | cksum | cut -d' ' -f1)"

mkdir -p "$STATE/.config" "$STATE/.ssh" "$STATE/.aws"
touch "$STATE/.terraformrc"
chmod 700 "$STATE"

# Earlier versions kept these inside the project. Point at the new place, but
# leave moving credentials to the user.
for old in .config .ssh .aws .terraformrc; do
  if [ -e "$PWD/$old" ]; then
    echo "Note: $PWD/$old is from an older docker-start.sh and is no longer used." >&2
    echo "      To keep it: mv \"$PWD/$old\" \"$STATE/\" (replacing the new empty one)" >&2
  fi
done

NAME="${PROJECT}-$RANDOM"
echo "Starting container $NAME from $IMAGE (state in $STATE)"
docker run -ti --rm \
  -v "$STATE/.config":/home/devops/.config \
  -v "$STATE/.ssh":/home/devops/.ssh \
  -v "$STATE/.aws":/home/devops/.aws \
  -v "$STATE/.terraformrc":/home/devops/.terraformrc \
  -v "$PWD":/work \
  -w /work \
  --name "$NAME" \
  "$IMAGE"
