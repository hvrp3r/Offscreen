#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TOOLS="$ROOT/extensions/.tools"

EXTISM_JS_VERSION="1.7.0"
BINARYEN_VERSION="125"

usage() {
  cat <<USAGE
Usage: scripts/extensions.sh <command>

  setup      Download the compilers into extensions/.tools
  build      Type-check, compile and package every extension
  fixtures   Recompile the WebAssembly fixtures of the core tests
USAGE
}

fetch() {
  local url="$1" sha256="$2" file="$3"
  curl --fail --silent --show-error --location --output "$file" "$url"
  echo "$sha256  $file" | sha256sum --check --quiet
}

setup() {
  local platform extism_sha256 binaryen_sha256 exe=""
  case "$(uname -s)" in
    Linux)
      platform="linux"
      extism_sha256="63b72da2f5e88655522dc21477de549f238a2f40546a69ce4e0fce7e78654035"
      binaryen_sha256="7c3bc16599c8274a04d34a504fe4be2047884f900e0e2da2f6fb9cd667183be4"
      ;;
    MINGW* | MSYS*)
      platform="windows"
      exe=".exe"
      extism_sha256="409ac023f88f79d763fbf9dd5bb5d9b2fd595ac452e0822d49bf7d05bf6794be"
      binaryen_sha256="7d20f9f22ee1d1a195aecccb21390f8c599b5025219520c7c9f04673b39d2c20"
      ;;
    *)
      echo "Extensions build on x86-64 Linux and Windows." >&2
      exit 1
      ;;
  esac

  local stamp="$TOOLS/$platform-extism-js-$EXTISM_JS_VERSION-binaryen-$BINARYEN_VERSION"
  [ -f "$stamp" ] && return
  rm -rf "$TOOLS"
  mkdir -p "$TOOLS"
  (
    # Relative paths: GNU tar reads a drive letter as a remote host.
    cd "$TOOLS"
    local extism="extism-js-x86_64-$platform-v$EXTISM_JS_VERSION.gz"
    fetch "https://github.com/extism/js-pdk/releases/download/v$EXTISM_JS_VERSION/$extism" \
      "$extism_sha256" "$extism"
    gzip --decompress --stdout "$extism" >"extism-js$exe"
    chmod +x "extism-js$exe"

    local binaryen="binaryen-version_$BINARYEN_VERSION-x86_64-$platform.tar.gz"
    fetch "https://github.com/WebAssembly/binaryen/releases/download/version_$BINARYEN_VERSION/$binaryen" \
      "$binaryen_sha256" "$binaryen"
    tar --extract --gzip --file "$binaryen" --strip-components 1
    rm "$extism" "$binaryen"
  )
  touch "$stamp"
}

build() {
  setup
  export PATH="$TOOLS:$TOOLS/bin:$PATH"
  local python
  python="$(command -v python3 || command -v python)"
  for manifest in "$ROOT"/extensions/*/manifest.json; do
    (
      cd "$(dirname "$manifest")"
      name="$(basename "$PWD")"
      echo "== $name"
      npm ci --no-audit --no-fund --loglevel=error
      npx tsc --noEmit
      rm -rf dist
      mkdir -p dist/package
      npx esbuild src/index.ts --bundle --format=cjs --target=es2020 --log-level=warning \
        --outfile=dist/index.js
      extism-js dist/index.js -i src/interface.d.ts -o dist/package/plugin.wasm
      cp manifest.json "$ROOT/LICENSE" dist/package/
      cd dist/package
      "$python" -I -m zipfile -c "../$name.offx" \
        manifest.json plugin.wasm LICENSE
    )
  done
}

fixtures() {
  setup
  # Relative paths: the compiler cannot open the paths of Git Bash.
  cd "$ROOT/core/tests/Offscreen.Extensions.Tests/Fixtures"
  for source in *.wat; do
    "$TOOLS/bin/wasm-as" "$source" --output "${source%.wat}.wasm"
  done
}

case "${1:-}" in
  setup)
    setup
    ;;
  build)
    build
    ;;
  fixtures)
    fixtures
    ;;
  *)
    usage
    exit 1
    ;;
esac
