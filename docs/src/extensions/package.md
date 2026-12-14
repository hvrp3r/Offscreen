# Package and manifest

## Package

A package is a zip archive whose name ends in `.offx`, with these entries at its root:

| Entry | Content | Limit |
|---|---|---|
| `manifest.json` | What the extension is and what it asks for | 64 KiB |
| `plugin.wasm` | The WebAssembly module | 16 MiB |

Both are required. The core reads them in memory, never writes the package to disk and ignores any other entry. Put the license of your extension in a `LICENSE` entry.

## Manifest

`manifest.json` is a JSON object encoded in UTF-8 **without** a byte order mark, which some Windows editors and Windows PowerShell add.

```json
{
  "id": "org.example.commons-videos",
  "name": "Commons videos",
  "version": "1.0.0",
  "apiVersion": "^1.0",
  "author": "Your name",
  "description": "Freely licensed videos from Wikimedia Commons.",
  "license": "AGPL-3.0-or-later",
  "types": ["source"],
  "permissions": ["network"],
  "hosts": ["commons.wikimedia.org", "upload.wikimedia.org", "thumb.wikimedia.org"]
}
```

| Field | Required | Rule |
|---|---|---|
| `id` | Yes | Reverse domain name in lowercase letters, digits and hyphens, such as `org.example.videos`. 100 characters at most. It identifies the extension in the configuration and in the library, so never change it |
| `name` | Yes | 1 to 60 characters, shown to the user |
| `version` | Yes | `major.minor.patch`, with an optional suffix such as `-beta.1`. 40 characters at most |
| `apiVersion` | Yes | `^major.minor`, the lowest extension API the package works with |
| `author` | Yes | 1 to 100 characters |
| `description` | Yes | 1 to 300 characters |
| `license` | No | SPDX expression, 100 characters at most |
| `types` | Yes | At least one of `source`, `metadata`, `widget`, `service` and `theme`. The core loads a package only if it includes `source` |
| `permissions` | Yes | `[]` or `["network"]` |
| `hosts` | With `network` | 1 to 20 public host names |

An unknown field or a duplicate key is an error. The only other accepted key is `$schema`, which lets an editor check the file against [the schema](https://github.com/hvrp3r/Offscreen/blob/main/sdk/schemas/manifest.schema.json) that the core itself applies.

The core provides API 1.0. It loads a package that asks for the same major version and at most the same minor version.

## Permissions

A permission is a group of functions of the core. There is one today:

| Permission | Grants |
|---|---|
| `network` | `http_get`: outgoing HTTPS requests to the hosts of the manifest |

A permission applies only if the manifest requests it **and** the person running the core grants it. A module that imports a function without the permission does not load.

Grants are part of the configuration of the core, by extension id. In `appsettings.json`:

```json
{
  "Extensions": {
    "Grants": {
      "org.example.commons-videos": ["network"]
    }
  }
}
```

The same grant on the command line is `--Extensions:Grants:org.example.commons-videos:0=network`.

## Hosts

`hosts` lists the only places the extension may reach. It applies to the requests the extension makes and to the addresses it returns: videos, posters and pages.

- A host is a public DNS name, such as `archive.org`. IP addresses and names without a dot are refused.
- `*.example.org` covers every subdomain of `example.org`, but not `example.org` itself.
- Only `https` on its default port is allowed, without a user name in the address.

A content source without hosts cannot play anything, so it needs the `network` permission even if it makes no request. List as few hosts as possible: the user will be asked to accept them.

## Building a package

`scripts/extensions.sh build` packages every extension of the repository. It runs `npm ci`, type-checks with `tsc`, and puts the `LICENSE` of the repository in the package.

To build outside the repository, or with another license, you need [`extism-js`](https://github.com/extism/js-pdk/releases) 1.7.0 and [Binaryen](https://github.com/WebAssembly/binaryen/releases) 125 on your `PATH`. From a folder laid out as in the [tutorial](tutorial.md), with your `LICENSE` file, after `npm install`:

```sh
npx tsc --noEmit
mkdir -p dist/package
npx esbuild src/index.ts --bundle --format=cjs --target=es2020 --outfile=dist/index.js
extism-js dist/index.js -i src/interface.d.ts -o dist/package/plugin.wasm
cp manifest.json LICENSE dist/package/
(cd dist/package && python -m zipfile -c ../my-extension.offx manifest.json plugin.wasm LICENSE)
```

Any language that compiles to WebAssembly with the [Extism plugin conventions](https://extism.org/docs/concepts/pdk) should work, since the core only sees the module. Only TypeScript is used and tested in this repository.
