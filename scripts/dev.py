#!/usr/bin/env python3
"""Runs the media center on the sample library, or every test, from a checkout.
Called by dev.sh and dev.ps1, which install the system packages it relies on.
"""

import argparse
import contextlib
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOOLS = Path.home() / ".offscreen-dev"
HOST = ROOT / "core" / "src" / "Offscreen.Host"
LIBRARY = ROOT / "samples" / "media"
DATA = ROOT / "samples" / "data"
WINDOWS = os.name == "nt"
PORT = 8420
API = f"http://127.0.0.1:{PORT}/api/v1"


def step(message):
    print(f"\n== {message}", flush=True)


def command_line(*command):
    # Windows only finds flutter.bat when given its full path.
    return [shutil.which(command[0]) or command[0], *command[1:]]


def run(*command, cwd=ROOT):
    subprocess.run(command_line(*command), cwd=cwd, check=True)


def output(*command):
    try:
        result = subprocess.run(command_line(*command), cwd=ROOT, capture_output=True, text=True)
    except FileNotFoundError:
        return None
    return result.stdout if result.returncode == 0 else None


def git_bash():
    if not WINDOWS:
        return "bash"
    # A plain "bash" can be the one of WSL.
    return str(Path(output("git", "--exec-path").strip()).parents[2] / "bin" / "bash.exe")


def use_local_tools():
    dotnet = TOOLS / "dotnet"
    flutter = TOOLS / "flutter" / "bin"
    for folder in (dotnet, flutter):
        if folder.is_dir() and str(folder) not in os.environ["PATH"]:
            os.environ["PATH"] = f"{folder}{os.pathsep}{os.environ['PATH']}"
    if dotnet.is_dir():
        os.environ["DOTNET_ROOT"] = str(dotnet)


def ensure_dotnet():
    # Run from the root, dotnet fails unless it has the SDK that global.json asks for.
    if output("dotnet", "--version"):
        return
    step("Installing the .NET SDK")
    TOOLS.mkdir(exist_ok=True)
    name = "dotnet-install.ps1" if WINDOWS else "dotnet-install.sh"
    installer = TOOLS / name
    urllib.request.urlretrieve(f"https://dot.net/v1/{name}", installer)
    target = str(TOOLS / "dotnet")
    settings = str(ROOT / "global.json")
    if WINDOWS:
        run("powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(installer),
            "-JSonFile", settings, "-InstallDir", target)
    else:
        run("bash", str(installer), "--jsonfile", settings, "--install-dir", target)
    use_local_tools()


def pinned_flutter():
    action = ROOT / ".github" / "actions" / "setup-flutter" / "action.yml"
    return re.search(r"flutter-version:\s*(\S+)", action.read_text(encoding="utf-8")).group(1)


def flutter_version():
    found = re.search(r'"frameworkVersion":\s*"([^"]+)"', output("flutter", "--version", "--machine") or "")
    return found.group(1) if found else None


def ensure_flutter():
    version = pinned_flutter()
    if flutter_version() == version:
        return
    step(f"Installing Flutter {version}")
    checkout = TOOLS / "flutter"
    if (checkout / ".git").is_dir():
        run("git", "-C", str(checkout), "fetch", "--depth", "1", "origin", f"refs/tags/{version}:refs/tags/{version}")
        run("git", "-C", str(checkout), "checkout", "--force", version)
    else:
        TOOLS.mkdir(exist_ok=True)
        run("git", "clone", "--depth", "1", "--branch", version, "-c", "core.autocrlf=false",
            "-c", "core.longpaths=true", "https://github.com/flutter/flutter.git", str(checkout))
    use_local_tools()
    run("flutter", "--version")


def provide_python3():
    # extensions.sh prefers python3, which on Windows is often missing or the Microsoft Store placeholder.
    if not WINDOWS or output("python3", "-c", "print()"):
        return
    folder = TOOLS / "bin"
    folder.mkdir(parents=True, exist_ok=True)
    python = Path(sys.executable).as_posix()
    (folder / "python3").write_text(f'#!/bin/sh\nexec "{python}" "$@"\n', encoding="utf-8", newline="\n")
    os.environ["PATH"] = f"{folder}{os.pathsep}{os.environ['PATH']}"


def build_extensions():
    step("Building the extensions")
    provide_python3()
    run(git_bash(), "scripts/extensions.sh", "build")


def check_port():
    with socket.socket() as probe:
        probe.settimeout(1)
        if probe.connect_ex(("127.0.0.1", PORT)) == 0:
            sys.exit(f"Port {PORT} is taken, probably by a core or an installed Offscreen. "
                     "Close it and run the command again.")


def call(path, body=None):
    request = urllib.request.Request(API + path, headers={"Content-Type": "application/json"})
    if body is not None:
        request.data = json.dumps(body).encode()
    with urllib.request.urlopen(request, timeout=600) as response:
        return json.load(response)


@contextlib.contextmanager
def downloading_library():
    LIBRARY.mkdir(parents=True, exist_ok=True)
    # In the background: a host can ask for minutes of waiting between two files.
    with (DATA / "download.log").open("w") as log:
        download = subprocess.Popen([sys.executable, "-u", str(ROOT / "scripts" / "sample-library.py")],
                                    stdout=log, stderr=subprocess.STDOUT)
        try:
            yield download
        finally:
            if download.poll() is None:
                download.terminate()


@contextlib.contextmanager
def running_core():
    log = DATA / "core.log"
    environment = os.environ | {
        "OFFSCREEN_DataDir": str(DATA),
        "OFFSCREEN_SERVER__PORT": str(PORT),
        # The core stops with this script, however the script ends.
        "OFFSCREEN_SERVER__STOPONINPUTCLOSE": "true",
    }
    with log.open("w") as stream:
        core = subprocess.Popen(command_line("dotnet", "run", "--no-build", "--project", str(HOST)),
                                cwd=ROOT, env=environment, stdin=subprocess.PIPE,
                                stdout=stream, stderr=subprocess.STDOUT)
        try:
            deadline = time.monotonic() + 60
            while True:
                try:
                    call("/health")
                    break
                except OSError:
                    if core.poll() is not None or time.monotonic() > deadline:
                        sys.exit("The core did not start:\n" + log.read_text(errors="replace"))
                    time.sleep(0.5)
            yield
        finally:
            core.stdin.close()
            try:
                core.wait(timeout=10)
            except subprocess.TimeoutExpired:
                core.kill()


def add_library():
    try:
        source = call("/sources", {"name": "Sample library", "kind": "local", "uri": str(LIBRARY)})
    except urllib.error.HTTPError as error:
        if error.code != 409:
            raise
        source = next(s for s in call("/sources") if s["name"] == "Sample library")
    scan(source["id"])
    return source["id"]


def scan(source):
    call(f"/sources/{source}/scan", {})


def scan_when_downloaded(download, source):
    failed = download.wait() != 0
    # The core is gone when the app was closed in the meantime.
    with contextlib.suppress(OSError):
        scan(source)
        print("Some sample files are missing, run start again." if failed
              else "The sample library is complete.", flush=True)


def start():
    started = time.monotonic()
    check_port()
    DATA.mkdir(parents=True, exist_ok=True)
    (DATA / ".gitignore").write_text("*\n", encoding="utf-8")

    step("Downloading the sample library in the background, see samples/data/download.log")
    with downloading_library() as download:
        ensure_dotnet()
        ensure_flutter()
        build_extensions()
        step("Building the core")
        run("dotnet", "build", str(HOST), "--nologo")
        step("Resolving the client dependencies")
        run("flutter", "pub", "get", cwd=ROOT / "clients")

        step("Starting the core and scanning the sample library")
        with running_core():
            source = add_library()
            step(f"Launching the media center, set up in {time.monotonic() - started:.0f} s")
            if download.poll() is None:
                progress = (DATA / "download.log").read_text(errors="replace").strip().splitlines()
                print(f"Still downloading, the files join the library when done: {progress[-1].strip()}")
            print('On first launch, choose "This computer". Press q here to quit.', flush=True)
            threading.Thread(target=scan_when_downloaded, args=(download, source), daemon=True).start()
            run("flutter", "run", "-d", "windows" if WINDOWS else "linux",
                cwd=ROOT / "clients" / "apps" / "tv")

        if download.poll() is None:
            print("Finishing the download. Ctrl+C stops it, and the next start resumes.", flush=True)
            download.wait()
    return 0


def test():
    ensure_dotnet()
    ensure_flutter()
    build_extensions()

    suites = {
        "core": ("dotnet", "test", "--solution", "core/Offscreen.slnx"),
        "clients": (git_bash(), "scripts/clients.sh", "test"),
    }
    results = {}
    for name, command in suites.items():
        step(f"Testing the {name}")
        started = time.monotonic()
        passed = subprocess.run(command_line(*command), cwd=ROOT).returncode == 0
        results[name] = f"{'passed' if passed else 'FAILED'} in {time.monotonic() - started:.0f} s"

    step("Results")
    for name, result in results.items():
        print(f"    {name:8} {result}")
    return 1 if any(result.startswith("FAILED") for result in results.values()) else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command", choices=["start", "test"])
    command = parser.parse_args().command
    sys.stdout.reconfigure(errors="replace")
    if WINDOWS:
        # Started from Git Bash, PWD holds C:/..., which a nested bash would put in PATH.
        os.environ.pop("PWD", None)
    use_local_tools()
    try:
        return start() if command == "start" else test()
    except subprocess.CalledProcessError as error:
        print(f"\nFailed: {subprocess.list2cmdline(error.cmd)}")
        return 1
    except KeyboardInterrupt:
        return 130


if __name__ == "__main__":
    sys.exit(main())
