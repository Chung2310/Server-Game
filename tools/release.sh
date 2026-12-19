#!/usr/bin/env bash
set -euo pipefail
umask 077
export COMPOSE_PROJECT_NAME="arena-$1"
export DOCKER_CONFIG
DOCKER_CONFIG=$(mktemp -d)
trap 'rm -rf "$DOCKER_CONFIG"' EXIT
docker login ghcr.io -u "$2" --password-stdin
docker compose config --quiet
docker compose pull arena
start() {
  docker compose up -d --pull never --wait --wait-timeout 75 arena || return 1
  local id
  id=$(docker compose ps -q arena) || return 1
  docker logs "$id" 2>&1 | grep -F 'MongoDB accounts ready' >/dev/null
}
if start; then
  ln -sfn "$(basename "$PWD")" ../current
  echo "Arena WebSocket and MongoDB ready"
else
  echo "Release failed readiness checks"
  docker compose ps -a
  if [[ -d ../current ]]; then
    echo "Restoring previous release"
    (cd ../current && start)
  fi
  exit 1
fi
