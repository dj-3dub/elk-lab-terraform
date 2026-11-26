#!/usr/bin/env bash
# Runs Terraform against the terraform/ directory.
#
# Uses the local terraform binary when it's installed. Otherwise runs the
# official hashicorp/terraform image, pinned to the version in
# .terraform-version, so the only prerequisite is Docker.
#
# Usage:   scripts/terraform.sh <terraform arguments>
# Example: scripts/terraform.sh plan
#
# Environment:
#   TF_USE_DOCKER=always   use the container even if terraform is installed
#   TF_VAR_*, TF_LOG, ...  passed through to the container
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tf_dir="$repo_root/terraform"

if [[ "${TF_USE_DOCKER:-auto}" != "always" ]] && command -v terraform >/dev/null 2>&1; then
  exec terraform -chdir="$tf_dir" "$@"
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "Neither terraform nor docker is installed." >&2
  exit 1
fi

version="$(tr -d '[:space:]' < "$repo_root/.terraform-version")"
socket="/var/run/docker.sock"
socket_gid="$(stat -c %g "$socket" 2>/dev/null || stat -f %g "$socket")"

args=(
  --rm
  --interactive
  # Terraform reaches Elasticsearch and Kibana on localhost.
  --network host
  # Files Terraform writes (state, .terraform/) stay owned by you.
  --user "$(id -u):$(id -g)"
  --group-add "$socket_gid"
  --env HOME=/tmp
  --env CHECKPOINT_DISABLE=1
  --volume "$socket:$socket"
  # Same path inside and out, because the Docker daemon resolves bind-mount
  # sources (such as demo-logs/) on the host.
  --volume "$repo_root:$repo_root"
  --workdir "$tf_dir"
)

# Allocate a terminal only when there is one, so apply can prompt for approval.
if [[ -t 0 && -t 1 ]]; then
  args+=(--tty)
fi

while IFS= read -r name; do
  args+=(--env "$name")
done < <(compgen -e | grep -E '^TF_' | grep -v '^TF_USE_DOCKER$' || true)

exec docker run "${args[@]}" "hashicorp/terraform:$version" "$@"
