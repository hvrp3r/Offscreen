#!/usr/bin/env bash
# Installs the .deb from dist/, checks the core answers and the TV client stays up.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

sudo apt-get install -y "$(ls "$ROOT"/dist/*.deb)"

data="$(mktemp -d)"
OFFSCREEN_DATADIR="$data" offscreen-core &
core=$!
trap 'kill "$core"; rm -rf "$data"' EXIT
curl --fail --silent --show-error --retry 20 --retry-delay 1 --retry-connrefused \
  http://127.0.0.1:8420/api/v1/health
echo
# Loading it needs the native extension runtime.
curl --fail --silent --show-error http://127.0.0.1:8420/api/v1/content | grep -q org.offscreen.internet-archive

status=0
xvfb-run -a timeout 20 offscreen "$ROOT/clients/apps/tv/integration_test/media/sample.mp4" || status=$?
if [ "$status" != 124 ]; then
  echo "The TV client exited on its own with status $status." >&2
  exit 1
fi
