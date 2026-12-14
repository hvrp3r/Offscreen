#!/usr/bin/env python3
"""Installs the sample library described in sample-library.json and reports what the
core recognizes in it.
"""

import argparse
import hashlib
import http.client
import json
import os
import socket
import sqlite3
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
from contextlib import closing
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = Path(__file__).resolve().with_suffix(".json")
DEFAULT_DEST = ROOT / "samples" / "media"
USER_AGENT = "sample-library/1.0"
MAX_DELAY = 900


def works():
    return json.loads(MANIFEST.read_text(encoding="utf-8"))["works"]


def is_installed(target, file):
    if not target.is_file() or target.stat().st_size != file["size"]:
        return False
    digest = hashlib.sha1()
    with target.open("rb") as stream:
        while block := stream.read(1 << 20):
            digest.update(block)
    return digest.hexdigest() == file["sha1"]


def download(target, file):
    partial = target.with_name(target.name + ".part")
    request = urllib.request.Request(file["url"], headers={"User-Agent": USER_AGENT})
    for delay in (5, 20, 60, None):
        try:
            with urllib.request.urlopen(request, timeout=60) as response, partial.open("wb") as out:
                while block := response.read(1 << 20):
                    out.write(block)
            if not is_installed(partial, file):
                raise OSError("size or checksum differs from the manifest")
            partial.replace(target)
            return
        except (OSError, http.client.HTTPException) as error:
            partial.unlink(missing_ok=True)
            rejected = isinstance(error, urllib.error.HTTPError) and error.code < 500 and error.code != 429
            if delay is None or rejected:
                raise
            # Wikimedia refuses further requests until the delay it asks for has passed.
            headers = getattr(error, "headers", None)
            requested = headers.get("Retry-After", "") if headers else ""
            if requested.isdigit():
                delay = max(delay, min(int(requested), MAX_DELAY))
            if delay > 60:
                print(f"    server asks to wait {delay} s", flush=True)
            time.sleep(delay)


def write_license(target, work, file):
    lines = [
        f"Title: {work['title']}",
        f"Author: {work['author']}",
        f"License: {work['license']}",
        f"License URL: {work['license_url']}",
        f"Source: {work['source']}",
        f"File: {file['url']}",
    ]
    target.with_name(target.name + ".license.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")


def install(dest):
    entries = [(work, file) for work in works() for file in work["files"]]
    total = sum(file["size"] for _, file in entries)
    print(f"Installing {len(entries)} files ({total / 1e6:.0f} MB) into {dest}")

    failed = []
    for index, (work, file) in enumerate(entries, 1):
        target = dest / file["path"]
        target.parent.mkdir(parents=True, exist_ok=True)
        present = is_installed(target, file)
        print(f"[{index}/{len(entries)}] {file['path']}" + (" (present)" if present else ""), flush=True)
        try:
            if not present:
                download(target, file)
            write_license(target, work, file)
        except (OSError, http.client.HTTPException) as error:
            print(f"    failed: {error}")
            failed.append(file["path"])

    if failed:
        print(f"Failed: {len(failed)}. Run the command again to retry.")
        return 1
    print(f"Done. Add {dest} as a source in Offscreen.")
    return 0


def free_port():
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def call(url, body=None):
    request = urllib.request.Request(url, headers={"Content-Type": "application/json"})
    if body is not None:
        request.data = json.dumps(body).encode()
    with urllib.request.urlopen(request, timeout=600) as response:
        return json.load(response)


def scan(dest, work_dir):
    """Scans dest with a core of its own, so the developer's library is left untouched."""
    build = work_dir / "core"
    print("Building the core...", flush=True)
    subprocess.run(
        ["dotnet", "build", str(ROOT / "core" / "src" / "Offscreen.Host"), "--output", str(build),
         "--nologo", "--verbosity", "quiet"],
        check=True)

    port = free_port()
    environment = os.environ | {"OFFSCREEN_DataDir": str(work_dir / "data"), "OFFSCREEN_Server__Port": str(port)}
    api = f"http://127.0.0.1:{port}/api/v1"
    with (work_dir / "core.log").open("w") as log:
        core = subprocess.Popen(["dotnet", "offscreen-core.dll"], cwd=build, env=environment,
                                stdout=log, stderr=subprocess.STDOUT)
        try:
            deadline = time.monotonic() + 60
            while True:
                try:
                    call(api + "/health")
                    break
                except OSError:
                    if core.poll() is not None or time.monotonic() > deadline:
                        sys.exit("The core did not start:\n" + (work_dir / "core.log").read_text(errors="replace"))
                    time.sleep(0.5)
            source = call(api + "/sources", {"name": "Sample library", "kind": "local", "uri": str(dest)})
            print("Scanning...", flush=True)
            call(f"{api}/sources/{source['id']}/scan", {})
        finally:
            core.terminate()
            core.wait()

    return read_library(work_dir / "data" / "offscreen.db", dest)


def read_library(database, dest):
    queries = {
        ("movie", "title", "year"):
            "SELECT f.path, m.title, m.year FROM movies m JOIN media_files f ON f.id = m.file_id",
        ("episode", "series", "season", "episode", "title"):
            "SELECT f.path, s.title, n.season_number, e.episode_number, e.title FROM episodes e "
            "JOIN media_files f ON f.id = e.file_id JOIN seasons n ON n.id = e.season_id "
            "JOIN series s ON s.id = n.series_id",
        ("track", "title", "artist", "album", "number"):
            "SELECT f.path, t.title, a.name, b.title, t.track_number FROM tracks t "
            "JOIN media_files f ON f.id = t.file_id LEFT JOIN artists a ON a.id = t.artist_id "
            "LEFT JOIN albums b ON b.id = t.album_id",
    }
    found = {}
    with closing(sqlite3.connect(database)) as connection:
        for (kind, *fields), query in queries.items():
            for path, *values in connection.execute(query):
                relative = Path(os.path.relpath(path, dest)).as_posix()
                found[relative] = {"kind": kind} | dict(zip(fields, values))
    return found


def describe(item):
    if item is None:
        return "not indexed"
    return item["kind"] + ": " + ", ".join(f"{key}={value!r}" for key, value in item.items() if key != "kind")


def report(found):
    totals = {}
    mismatches = []
    for work in works():
        for file in work["files"]:
            expected = file["expected"]
            actual = found.get(file["path"])
            count = totals.setdefault(expected["kind"], [0, 0])
            count[1] += 1
            if actual == expected:
                count[0] += 1
            else:
                mismatches.append((file["path"], expected, actual))

    for path, expected, actual in mismatches:
        print(f"\n{path}\n    expected {describe(expected)}\n    got      {describe(actual)}")
    print("\nRecognized as expected:")
    for kind, (matched, total) in totals.items():
        print(f"    {kind:8} {matched}/{total}")


def check(dest, names_only):
    with tempfile.TemporaryDirectory(prefix="sample-library-", ignore_cleanup_errors=True) as temporary:
        work_dir = Path(temporary).resolve()
        if names_only:
            dest = work_dir / "media"
            for work in works():
                for file in work["files"]:
                    target = dest / file["path"]
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.touch()
        elif not dest.is_dir():
            sys.exit(f"{dest} does not exist. Install the library first, or pass --names-only.")
        report(scan(dest, work_dir))
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", nargs="?", choices=["install", "check"], default="install")
    parser.add_argument("--dest", type=Path, default=DEFAULT_DEST, help="library folder (default: samples/media)")
    parser.add_argument("--names-only", action="store_true",
                        help="check recognition on empty files with the same names, without downloading")
    options = parser.parse_args()
    sys.stdout.reconfigure(errors="replace")

    dest = options.dest.resolve()
    if options.command == "check":
        return check(dest, options.names_only)
    return install(dest)


if __name__ == "__main__":
    sys.exit(main())
