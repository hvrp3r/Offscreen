#!/usr/bin/env python3
"""Lists the licenses of the .NET, Dart and npm dependencies and fails on one that
cannot be combined with AGPL-3.0-or-later.

Restore the .NET solution and resolve the Flutter workspace first.
"""

import argparse
import json
import re
import sys
import xml.etree.ElementTree as ElementTree
from pathlib import Path
from urllib.parse import unquote, urlparse
from urllib.request import url2pathname

ROOT = Path(__file__).resolve().parent.parent

COMPATIBLE = {
    "0BSD",
    "AGPL-3.0-only",
    "AGPL-3.0-or-later",
    "Apache-2.0",
    "BSD-2-Clause",
    "BSD-3-Clause",
    "BSL-1.0",
    "BlueOak-1.0.0",
    "CC0-1.0",
    "GPL-2.0-or-later",
    "GPL-3.0-only",
    "GPL-3.0-or-later",
    "ISC",
    "LGPL-2.1-only",
    "LGPL-2.1-or-later",
    "LGPL-3.0-only",
    "LGPL-3.0-or-later",
    "MIT",
    "MIT-0",
    "MPL-2.0",
    "Unlicense",
    "Zlib",
    "blessing",
}


class Dependency:
    def __init__(self, ecosystem, name, version, license):
        self.ecosystem = ecosystem
        self.name = name
        self.version = version
        self.license = license


def is_compatible(expression):
    """Evaluates an SPDX expression: one side of OR is enough, AND needs both."""
    tokens = re.findall(r"\(|\)|[^\s()]+", expression or "")

    def parse_or():
        result = parse_and()
        while tokens and tokens[0].upper() == "OR":
            tokens.pop(0)
            right = parse_and()
            result = result or right
        return result

    def parse_and():
        result = parse_term()
        while tokens and tokens[0].upper() == "AND":
            tokens.pop(0)
            right = parse_term()
            result = result and right
        return result

    def parse_term():
        if not tokens:
            return False
        token = tokens.pop(0)
        if token == "(":
            result = parse_or()
            if tokens:
                tokens.pop(0)
            return result
        if tokens and tokens[0].upper() == "WITH":
            del tokens[:2]
        return token in COMPATIBLE

    return parse_or() and not tokens


def classify(text):
    """Returns the SPDX expression of a license file, or None when unrecognized."""
    text = " ".join(text.split()).lower()
    # The MPL names the GNU licenses as secondary ones, so it has to be matched first.
    if text.startswith("mozilla public license version 2.0"):
        return "MPL-2.0"
    found = []
    if "gnu affero general public license version 3" in text:
        found.append("AGPL-3.0-only")
    elif "gnu lesser general public license version 3" in text:
        found.append("LGPL-3.0-only")
    elif "gnu lesser general public license version 2.1" in text:
        found.append("LGPL-2.1-only")
    elif "gnu general public license version 3" in text:
        found.append("GPL-3.0-only")
    elif "gnu general public license" in text:
        return None
    if "apache license" in text and "version 2.0" in text:
        found.append("Apache-2.0")
    if "permission is hereby granted, free of charge" in text:
        found.append("MIT")
    if "redistribution and use in source and binary forms" in text:
        endorsement = "neither the name" in text or "endorse or promote" in text
        found.append("BSD-3-Clause" if endorsement else "BSD-2-Clause")
    if "permission to use, copy, modify, and/or distribute this software" in text:
        found.append("ISC")
    if "altered source versions must be plainly marked" in text:
        found.append("Zlib")
    if "sqlite is public domain" in text:
        found.append("blessing")
    return " AND ".join(found) or None


def nuget_license(folder):
    nuspec = next(folder.glob("*.nuspec"))
    metadata = {
        element.tag.rpartition("}")[2]: element
        for element in ElementTree.parse(nuspec).getroot().iter()
    }
    license = metadata.get("license")
    if license is None:
        url = metadata.get("licenseUrl")
        return None if url is None else url.text
    if license.get("type") == "expression":
        return license.text
    return classify((folder / license.text).read_text(encoding="utf-8-sig", errors="replace"))


def nuget_dependencies():
    assets = sorted(ROOT.glob("core/**/obj/project.assets.json"))
    if not assets:
        sys.exit("No project.assets.json found: run `dotnet restore core/Offscreen.slnx` first.")
    packages = {}
    for path in assets:
        data = json.loads(path.read_text(encoding="utf-8-sig"))
        folders = [Path(folder) for folder in data["packageFolders"]]
        for key, library in data["libraries"].items():
            if library["type"] != "package":
                continue
            name, version = key.split("/")
            folder = next(f / library["path"] for f in folders if (f / library["path"]).is_dir())
            packages[name, version] = nuget_license(folder)
    return [Dependency("nuget", name, version, license) for (name, version), license in packages.items()]


def pub_dependencies():
    clients = ROOT / "clients"
    config = clients / ".dart_tool" / "package_config.json"
    if not config.is_file():
        sys.exit("No package_config.json found: run `scripts/clients.sh get` first.")

    locked = {}
    name = None
    for line in (clients / "pubspec.lock").read_text(encoding="utf-8").splitlines():
        if line == "sdks:":
            break
        if match := re.match(r"^  (\w+):$", line):
            name = match[1]
            locked[name] = {}
        elif name and (match := re.match(r'^    (source|version): "?([^"]+)"?$', line)):
            locked[name][match[1]] = match[2]

    roots = {}
    for package in json.loads(config.read_text(encoding="utf-8"))["packages"]:
        uri = urlparse(package["rootUri"])
        if uri.scheme == "file":
            roots[package["name"]] = Path(url2pathname(unquote(uri.path)))
        else:
            roots[package["name"]] = (config.parent / unquote(package["rootUri"])).resolve()

    dependencies = []
    for name, entry in locked.items():
        if entry.get("source") == "sdk":
            license = "BSD-3-Clause"
        else:
            license_file = next(
                (roots[name] / f for f in ("LICENSE", "LICENSE.md", "COPYING") if (roots[name] / f).is_file()),
                None,
            )
            license = license_file and classify(license_file.read_text(encoding="utf-8", errors="replace"))
        dependencies.append(Dependency("pub", name, entry.get("version", ""), license))
    return dependencies


def npm_dependencies():
    packages = {}
    for lock in ROOT.rglob("package-lock.json"):
        if "node_modules" in lock.parts or ".claude" in lock.relative_to(ROOT).parts:
            continue
        for path, package in json.loads(lock.read_text(encoding="utf-8")).get("packages", {}).items():
            if "node_modules/" not in path or package.get("link"):
                continue
            name = path.rpartition("node_modules/")[2]
            packages[name, package.get("version", "")] = package.get("license")
    return [Dependency("npm", name, version, license) for (name, version), license in packages.items()]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, help="also write the list to this Markdown file")
    args = parser.parse_args()

    dependencies = sorted(
        nuget_dependencies() + pub_dependencies() + npm_dependencies(),
        key=lambda d: (d.ecosystem, d.name.lower(), d.version),
    )

    failures = []
    lines = ["| Ecosystem | Package | Version | License |", "|---|---|---|---|"]
    for dependency in dependencies:
        license = dependency.license or "unknown"
        if not is_compatible(license):
            failures.append(f"{dependency.ecosystem}/{dependency.name} {dependency.version}: {license}")
        lines.append(f"| {dependency.ecosystem} | {dependency.name} | {dependency.version} | {license} |")

    report = "\n".join(lines) + "\n"
    print(report)
    if args.output:
        args.output.write_text(report, encoding="utf-8")

    if failures:
        print("Licenses that are not known to be compatible with AGPL-3.0:", file=sys.stderr)
        for failure in failures:
            print(f"  {failure}", file=sys.stderr)
        sys.exit(1)
    print(f"{len(dependencies)} dependencies, all compatible with AGPL-3.0.", file=sys.stderr)


if __name__ == "__main__":
    main()
