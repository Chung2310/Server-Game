#!/usr/bin/env bash
set -euo pipefail
: "${SSH_HOST:?Missing SSH_HOST}" "${SSH_USER:?Missing SSH_USER}" "${SSH_KEY:?Missing SSH_KEY}" "${ENV_FILE:?Missing ENV_FILE}"
umask 077
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
printf '%s\n' "$SSH_KEY" | tr -d '\r' > "$dir/key"
printf '%s\n' "$ENV_FILE" | tr -d '\r' > "$dir/server.env"
printf 'SERVER_IMAGE=%s\n' "$SERVER_IMAGE" > "$dir/.env"
printf '%s\n' "$KNOWN_HOSTS" > "$dir/known_hosts"
policy=accept-new
if [[ -n "$KNOWN_HOSTS" ]]; then policy=yes; fi
remote() {
  ssh -o BatchMode=yes -o ConnectTimeout=15 -o StrictHostKeyChecking="$policy" \
    -o UserKnownHostsFile="$dir/known_hosts" -i "$dir/key" -p "${SSH_PORT:-22}" "$SSH_USER@$SSH_HOST" "$@"
}
stage=staging
if [[ "$GITHUB_REF_NAME" == production ]]; then stage=production; fi
base="pixel-vfx-server/$stage"
release="$base/$GITHUB_RUN_ID-$GITHUB_RUN_ATTEMPT"
cp docker-compose.yml tools/release.sh "$dir/"
tar -C "$dir" -cf - server.env .env docker-compose.yml release.sh |
  remote "umask 077 && mkdir -p '$release' && tar -xf - -C '$release'"
printf '%s\n' "$GH_TOKEN" | remote "cd '$release' && bash release.sh '$stage' '$GITHUB_ACTOR'"
