#!/bin/bash
# Checks a built image: tests/smoke.sh <image>
# shellcheck disable=SC2016  # the checks expand inside the container
set -euo pipefail

image=$1
name="sandbox-smoke-$$"
volume="$name-home"
cleanup() { docker rm -f "$name" >/dev/null 2>&1; docker volume rm "$volume" >/dev/null 2>&1; }
trap cleanup EXIT

start() {
  # shellcheck disable=SC2086
  docker run -d --init --name "$name" --shm-size 1g -v "$volume:/home/claude" \
    ${SMOKE_RUN_ARGS:-} "$image" >/dev/null
  for _ in $(seq 60); do
    [ "$(docker inspect -f '{{.State.Health.Status}}' "$name")" = healthy ] && return 0
    sleep 2
  done
  docker logs "$name"
  echo "FAIL: container did not become healthy" >&2
  exit 1
}
run() { docker exec "$name" bash -c "$1"; }
check() {
  if run "$2"; then echo "ok: $1"; else echo "FAIL: $1" >&2; docker logs "$name" | tail -40; exit 1; fi
}

start
check "runs as claude"            '[ "$(whoami)" = claude ]'
check "Claude Code works"         'claude --version'
check "Claude knows the browser"  'claude mcp get browser | grep -q 127.0.0.1:9222'
check "browser MCP opens a page"  '
  {
    echo "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-06-18\",\"capabilities\":{},\"clientInfo\":{\"name\":\"smoke\",\"version\":\"1\"}}}"
    echo "{\"jsonrpc\":\"2.0\",\"method\":\"notifications/initialized\"}"
    echo "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"browser_navigate\",\"arguments\":{\"url\":\"http://127.0.0.1:6080/vnc.html\"}}}"
    sleep 15
  } | playwright-mcp --cdp-endpoint http://127.0.0.1:9222 | grep -q "Page Title: noVNC"'
check "live view needs password"  '[ -s ~/.config/sandbox/vnc-password ] && [ "$(stat -c %a ~/.config/sandbox/vnc-password)" = 600 ]'
check "npm -g installs"           'npm install -g semver >/dev/null && semver 1.2.3'
check "pip installs"              'pip install -q cowsay && python3 -c "import cowsay"'
check "apt installs"              'sudo apt-get update -qq && sudo apt-get install -y -qq figlet >/dev/null && figlet ok'
check "apt list holds only figlet" '[ "$(cat ~/.config/sandbox/apt-packages.txt)" = figlet ]'
run 'echo "sudo touch /etc/hook-ran" > ~/.config/sandbox/setup.sh; touch ~/workspace/kept'

docker rm -f "$name" >/dev/null
start
check "home survives a new container" 'test -e ~/workspace/kept && semver 1.2.3 && python3 -c "import cowsay"'
check "apt packages come back"    'for i in $(seq 60); do command -v figlet >/dev/null && test -e /etc/hook-ran && exit 0; sleep 2; done; exit 1'
check "browser starts again"      'curl -fsS http://127.0.0.1:9222/json/version >/dev/null'
run 'sudo apt-get remove -y -qq figlet >/dev/null'
check "removed packages are forgotten" '[ ! -s ~/.config/sandbox/apt-packages.txt ]'
echo "All checks passed"
