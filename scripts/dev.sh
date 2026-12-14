#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

case "${1:-}" in
  start | test) ;;
  *)
    cat <<USAGE
Usage: scripts/dev.sh <command>

  start   Install what is missing, download the sample library and launch the media center
  test    Run the tests of the core and of the clients
USAGE
    exit 1
    ;;
esac

# The .NET and Flutter SDKs are not listed: dev.py installs the pinned versions.
packages=(
  ca-certificates curl git unzip xz-utils zip python3 libicu-dev
  clang cmake g++ ninja-build pkg-config libglu1-mesa libgtk-3-dev liblzma-dev libmpv-dev
)
# Left alone when Node.js comes from elsewhere, as with nvm.
command -v npm >/dev/null || packages+=(nodejs npm)

if command -v apt-get >/dev/null; then
  missing=()
  for package in "${packages[@]}"; do
    dpkg-query --show --showformat='${Status}' "$package" 2>/dev/null | grep -q "ok installed" ||
      missing+=("$package")
  done
  if [ "${#missing[@]}" -gt 0 ]; then
    sudo=""
    [ "$(id -u)" -eq 0 ] || sudo="sudo"
    echo "== Installing ${missing[*]}"
    $sudo apt-get update
    $sudo apt-get install --yes "${missing[@]}"
  fi
else
  echo "Without apt, install these packages yourself: ${packages[*]}" >&2
fi

exec python3 "$ROOT/scripts/dev.py" "$1"
