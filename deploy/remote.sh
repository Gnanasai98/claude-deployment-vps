#!/bin/bash
# Runs on the VPS, in the deploy directory. The workflow copies it there with
# docker-compose.yml, sandbox.env and .env.new, and sends a registry token on
# standard input. Rolls back when the new container does not become healthy.
set -euo pipefail

cd "$(dirname "$0")"

registry_user=$1
IFS= read -r registry_token || true

if ! docker compose version >/dev/null 2>&1; then
  echo "Docker with the compose plugin is missing on this server. See README.md." >&2
  exit 1
fi
if ! docker info >/dev/null 2>&1; then
  echo "This user cannot use Docker. Run: sudo usermod -aG docker $(id -un)" >&2
  exit 1
fi

# The token expires with the workflow run, so keep it out of ~/.docker.
login_dir=$(mktemp -d)
trap 'rm -rf "$login_dir"' EXIT
image=$(sed -n 's/^SANDBOX_IMAGE=//p' .env.new)
printf '%s' "$registry_token" \
  | docker --config "$login_dir" login "${image%%/*}" -u "$registry_user" --password-stdin >/dev/null
docker --config "$login_dir" pull --quiet "$image"

healthy() {
  local status
  for _ in $(seq 60); do
    status=$(docker inspect -f '{{.State.Health.Status}}' claude-sandbox 2>/dev/null || true)
    [ "$status" = healthy ] && return 0
    sleep 3
  done
  return 1
}

[ -f .env ] && cp .env .env.previous
mv .env.new .env

if docker compose up -d --remove-orphans && healthy; then
  echo "Sandbox is running"
  docker image prune -f --filter label=org.opencontainers.image.title=claude-sandbox >/dev/null
  exit 0
fi

echo "The new container did not become healthy" >&2
docker compose ps >&2 || true
if [ -f .env.previous ]; then
  echo "Going back to the previous image" >&2
  mv .env.previous .env
  docker compose up -d
fi
exit 1
