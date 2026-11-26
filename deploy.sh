#!/usr/bin/env bash
# One-command deploy for the ELK lab. The only prerequisite is Docker:
# Terraform runs from the official container if it isn't installed.
#
# Usage:
#   ./deploy.sh            check prerequisites, then deploy (asks before applying)
#   ./deploy.sh -y         deploy without asking
#   ./deploy.sh down [-y]  remove the lab, including its data
#   ./deploy.sh status     show container status and the login details
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tf="$repo_root/scripts/terraform.sh"
min_map_count=262144
min_mem_gb=6

action="up"
auto_approve=false
for arg in "$@"; do
  case "$arg" in
    up | down | status) action="$arg" ;;
    -y | --yes) auto_approve=true ;;
    -h | --help)
      sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown argument: $arg (use --help)" >&2
      exit 2
      ;;
  esac
done

if [[ -t 1 ]]; then
  bold=$'\e[1m' green=$'\e[32m' yellow=$'\e[33m' red=$'\e[31m' reset=$'\e[0m'
else
  bold="" green="" yellow="" red="" reset=""
fi
ok() { echo "  ${green}✓${reset} $*"; }
warn() { echo "  ${yellow}!${reset} $*"; }
fail() {
  echo "  ${red}✗${reset} $1"
  shift
  for line in "$@"; do echo "      $line"; done
  exit 1
}

# Container prefix from Terraform state, or the default before the first deploy.
project_name() {
  local name
  name="$("$tf" output -raw project_name 2>/dev/null || true)"
  echo "${name:-elk-lab}"
}

stack_exists() {
  docker ps -aq --filter "name=^$(project_name)-es01$" | grep -q .
}

# ----- Prerequisite checks -----

check_prerequisites() {
  echo "${bold}Checking prerequisites${reset}"

  if [[ "$(uname -s)" != "Linux" ]]; then
    fail "This lab needs a Linux Docker host (found $(uname -s))." \
      "Filebeat and Metricbeat read host paths such as /proc and /var/lib/docker," \
      "which Docker Desktop on macOS and Windows doesn't provide. On Windows, use WSL 2" \
      "with Docker Engine installed inside the Linux distribution."
  fi
  ok "Linux host"

  if ! command -v docker >/dev/null 2>&1; then
    fail "Docker is not installed." \
      "Install Docker Engine: https://docs.docker.com/engine/install/" \
      "Then run ./deploy.sh again."
  fi
  if ! docker info >/dev/null 2>&1; then
    if [[ -S /var/run/docker.sock && ! -w /var/run/docker.sock ]]; then
      fail "Docker is installed, but your user can't use it." \
        "Run: sudo usermod -aG docker \"\$USER\"" \
        "Then log out and back in (or run: newgrp docker) and try again."
    fi
    fail "Docker is installed but the daemon isn't running." \
      "Run: sudo systemctl enable --now docker"
  fi
  ok "Docker $(docker version --format '{{.Server.Version}}' 2>/dev/null)"

  if command -v terraform >/dev/null 2>&1 && [[ "${TF_USE_DOCKER:-auto}" != "always" ]]; then
    ok "Terraform $(terraform version | head -1 | awk '{print $2}') (local install)"
  else
    ok "Terraform will run from the hashicorp/terraform container"
  fi

  local map_count
  map_count="$(cat /proc/sys/vm/max_map_count)"
  if ((map_count < min_map_count)); then
    warn "vm.max_map_count is $map_count; Elasticsearch needs at least $min_map_count."
    if [[ -t 0 ]]; then
      read -r -p "      Set it now with sudo (and keep it after reboots)? [Y/n] " reply
      if [[ ! "$reply" =~ ^[Nn] ]]; then
        sudo sysctl -q -w "vm.max_map_count=$min_map_count"
        echo "vm.max_map_count=$min_map_count" | sudo tee /etc/sysctl.d/99-elk-lab.conf >/dev/null
        ok "vm.max_map_count set to $min_map_count"
      else
        fail "Elasticsearch won't start without it." \
          "Run: sudo sysctl -w vm.max_map_count=$min_map_count"
      fi
    else
      fail "Elasticsearch won't start without it." \
        "Run: sudo sysctl -w vm.max_map_count=$min_map_count"
    fi
  else
    ok "vm.max_map_count is $map_count"
  fi

  local mem_gb
  mem_gb="$(awk '/MemAvailable/ {printf "%d", $2 / 1048576}' /proc/meminfo)"
  if ((mem_gb < min_mem_gb)); then
    warn "Only ${mem_gb} GB of memory is available; the lab needs about ${min_mem_gb} GB."
    warn "Lower es_java_opts and logstash_java_opts in terraform/terraform.tfvars if it fails to start."
  else
    ok "${mem_gb} GB of memory available"
  fi

  # Ports are only a problem if something other than this lab is using them.
  if ! stack_exists; then
    local port busy=()
    for port in 5601 9200 5044; do
      if (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null; then
        busy+=("$port")
      fi
    done
    if ((${#busy[@]} > 0)); then
      fail "Port(s) ${busy[*]} are already in use on this machine." \
        "Stop whatever is using them and try again."
    fi
    ok "Ports 5601, 9200 and 5044 are free"
  fi
}

# ----- Actions -----

print_access() {
  local password
  password="$("$tf" output -raw elastic_password 2>/dev/null || true)"
  echo
  echo "${bold}ELK lab is running${reset}"
  echo "  Kibana:    http://localhost:5601   (from other machines: http://$(hostname -I 2>/dev/null | awk '{print $1}'):5601)"
  echo "  Username:  elastic"
  echo "  Password:  ${password:-<run: scripts/terraform.sh output -raw elastic_password>}"
  echo
  echo "  Demo data: scripts/generate-nginx-logs.sh"
  if command -v python3 >/dev/null 2>&1; then
    echo "  Check:     scripts/smoke_check.py"
  fi
  echo "  Remove:    ./deploy.sh down"
}

deploy() {
  check_prerequisites
  echo
  echo "${bold}Deploying${reset} (the first run downloads about 3 GB of images and takes a few minutes)"
  "$tf" init -input=false >/dev/null
  if [[ "$auto_approve" == true ]]; then
    "$tf" apply -input=false -auto-approve
  else
    "$tf" apply
  fi
  print_access
}

destroy() {
  if ! command -v docker >/dev/null 2>&1; then
    fail "Docker is not installed, so there is nothing to remove."
  fi
  echo "${bold}Removing the ELK lab${reset} (containers, network, and the Elasticsearch data volume)"
  "$tf" init -input=false >/dev/null
  if [[ "$auto_approve" == true ]]; then
    "$tf" destroy -input=false -auto-approve
  else
    "$tf" destroy
  fi
}

status() {
  docker ps -a --filter "name=^$(project_name)-" --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"
  if stack_exists; then
    print_access
  fi
}

case "$action" in
  up) deploy ;;
  down) destroy ;;
  status) status ;;
esac
