#!/usr/bin/env bash
# Writes demo nginx access-log lines (combined format) for Filebeat to ship.
#
# Usage:
#   scripts/generate-nginx-logs.sh [-n COUNT] [-o FILE] [-f]
#
#   -n COUNT  number of lines to write (default 500), spread over the last hour
#   -o FILE   output file (default demo-logs/nginx/access.log in this repo,
#             which Filebeat reads through a read-only bind mount)
#   -f        after writing, keep appending one line per second until Ctrl-C
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
count=500
log_file="$repo_root/demo-logs/nginx/access.log"
follow=false

while getopts ":n:o:fh" opt; do
  case "$opt" in
    n) count="$OPTARG" ;;
    o) log_file="$OPTARG" ;;
    f) follow=true ;;
    h)
      sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "Unknown option: -$OPTARG (use -h for help)" >&2
      exit 2
      ;;
  esac
done

if ! [[ "$count" =~ ^[0-9]+$ ]]; then
  echo "COUNT must be a whole number" >&2
  exit 2
fi

mkdir -p "$(dirname "$log_file")"

# Mix of private addresses and public ones that resolve to different countries.
IPS=(
  "192.168.1.10" "10.0.0.25" "172.16.4.8"
  "8.8.8.8" "1.1.1.1" "81.2.69.142" "185.60.216.35"
  "133.242.0.3" "200.160.2.3" "202.12.27.33" "193.0.6.139"
)
METHODS=("GET" "GET" "GET" "GET" "POST" "POST" "PUT" "DELETE")
PATHS=("/" "/login" "/dashboard" "/api/users" "/api/orders" "/api/orders/42" "/admin" "/health" "/checkout" "/static/app.js")
STATUS_CODES=(200 200 200 200 200 200 201 301 304 400 401 403 404 404 500 502 503)
REFERRERS=("-" "-" "https://www.google.com/" "https://elk.lab/dashboard")
AGENTS=(
  "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
  "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Safari/605.1.15"
  "Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0"
  "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1"
  "curl/8.10.1"
  "Googlebot/2.1 (+http://www.google.com/bot.html)"
)

format_time() {
  # GNU date first, then BSD/macOS date.
  date -d "@$1" '+%d/%b/%Y:%H:%M:%S %z' 2>/dev/null || date -r "$1" '+%d/%b/%Y:%H:%M:%S %z'
}

log_line() {
  local ts="$1"
  printf '%s - - [%s] "%s %s HTTP/1.1" %s %s "%s" "%s"\n' \
    "${IPS[RANDOM % ${#IPS[@]}]}" \
    "$(format_time "$ts")" \
    "${METHODS[RANDOM % ${#METHODS[@]}]}" \
    "${PATHS[RANDOM % ${#PATHS[@]}]}" \
    "${STATUS_CODES[RANDOM % ${#STATUS_CODES[@]}]}" \
    "$((RANDOM % 5000 + 200))" \
    "${REFERRERS[RANDOM % ${#REFERRERS[@]}]}" \
    "${AGENTS[RANDOM % ${#AGENTS[@]}]}"
}

now=$(date +%s)
start=$((now - 3600))

# Sort the generated timestamps so the file reads like a real access log.
for ((i = 0; i < count; i++)); do
  echo $((start + RANDOM * 3600 / 32768))
done | sort -n | while read -r ts; do
  log_line "$ts"
done >> "$log_file"

echo "Wrote $count lines to $log_file"

if [[ "$follow" == true ]]; then
  echo "Appending one line per second. Press Ctrl-C to stop."
  while true; do
    log_line "$(date +%s)" >> "$log_file"
    sleep 1
  done
fi
