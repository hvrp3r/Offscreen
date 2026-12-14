# Extensions

> Status: draft. The core runs the content sources bundled with it and lists their items in the [library](unified-library.md); the other types, the SDK, installation and the catalog are designed but not built.

An extension adds a capability to Offscreen without changing its code. Anyone can write one, so the core treats every extension as untrusted. To write one, start with the [developer guide](../src/extensions/README.md).

## Package

An extension is a `.offx` file, a zip archive:

```text
manifest.json
plugin.wasm
LICENSE
```

The core reads the manifest and the module, and requires both. Data-only packages, such as themes, and translations and images inside a package are designed but not built.

### Manifest

```json
{
  "id": "org.offscreen.sleep-timer",
  "name": "Sleep timer",
  "version": "1.0.0",
  "apiVersion": "^1.0",
  "author": "Offscreen contributors",
  "description": "Stops playback after a chosen delay.",
  "license": "AGPL-3.0-or-later",
  "types": ["service", "widget"],
  "permissions": []
}
```

[`sdk/schemas/manifest.schema.json`](../../sdk/schemas/manifest.schema.json) lists every field. The core applies that same file when it reads a package, and the core tests apply it to every manifest under `extensions/`. An unknown field or a duplicate key is an error.

`apiVersion` is `^major.minor`: the core loads the package if it provides that major version and at least that minor version. The current API is 1.0. Event subscriptions and settings will add the `events` and `settings` fields.

## Types

| Type | Contract | Examples |
|---|---|---|
| `source` | Lists browsable collections and items, resolves a playable URL. | Internet Archive public domain films |
| `metadata` | Searches and returns details and artwork for a media kind. | TMDB, MusicBrainz, TVmaze, LRCLIB |
| `widget` | Returns a declarative UI tree for the home screen. | Sleep timer |
| `service` | Reacts to events and runs scheduled tasks. | Sleep timer |
| `theme` | Data only. See [Themes](themes.md). | Dark, light |

An extension can declare several types.

## Content source contract

A `source` extension exports three functions. Each reads one JSON value and writes one.

| Function | Input | Output |
|---|---|---|
| `source_collections` | `{}` | `{"collections": [{"id", "title", "description"}]}` |
| `source_items` | `{"collectionId", "cursor"}` | `{"items": [...], "nextCursor"}` |
| `source_resolve` | `{"itemId"}` | `{"url", "mimeType"}` |

An item has an `id`, a `title` and a `license` (`name` and `url`), and may have a `year`, an `overview`, a `credit`, a `durationSeconds`, a `posterUrl` and a `pageUrl`. `cursor` is absent on the first page and `nextCursor` on the last one.

The core does not trust the answer:

- An item without a title or without a license with an `https` URL is dropped.
- A playable, poster or page URL must be an `https` URL on one of the manifest hosts. A playable URL that is not is an error, and the two others are left out.

An extension reports a failure, such as an unreachable service, by throwing an error. The core passes the message on and keeps the extension loaded.

## Bundled extensions

At start, the core loads the `.offx` packages of the `extensions` folder beside its executable, and offers those of type `source` through the [control API](control-api.md#content-sources). `scripts/extensions.sh build` writes the packages of this repository, and building or publishing the core then copies them there.

Installation and consent are not built, so the configuration says which permissions each package gets:

```json
"Extensions": {
  "Grants": { "org.offscreen.internet-archive": ["network"] }
}
```

`Extensions:Directory` points the core at another folder. Packages are not signed, so whoever can write in that folder can use a granted id. A package that cannot be loaded, for instance because it needs a permission that is not granted, is logged and left out, and the core starts without it.

On Windows, the native runtime of the extensions, `extism.dll`, needs `vcruntime140.dll`, which the packages install beside the core.

Collection titles and descriptions are shown as the extension writes them: the contract has no translations yet.

## Permissions

| Permission | Grants |
|---|---|
| `network` | Outgoing HTTPS, limited to the hosts listed in the manifest |
| `library.read` | Read library items and metadata |
| `library.write` | Add or edit items provided by this extension |
| `playback.read` | Receive playback events and state |
| `playback.control` | Send playback commands |
| `profile.read` | Read the active profile's non-sensitive preferences |
| `storage` | Private key-value storage with a quota |
| `ui.home` | Contribute a widget to the home screen |
| `notifications` | Show notifications |

API 1.0 provides `network`. The manifest schema refuses the others until their host functions exist.

A permission is a group of host functions. The core links a group only when the manifest requests the permission and the user granted it, so a module that imports a function without its permission does not load. The user will see the requested permissions at install and on every update that asks for more.

### Network

`network` links `extism:host/user::http_get`, which takes `{"url"}` and returns `{"status", "body"}` or `{"error"}`. The core makes the request itself:

- Only `https` on the default port, to a host of the manifest. `*.example.org` covers subdomains, not `example.org`. IP addresses and single-label names cannot be listed.
- Redirects are followed at most five times, and each target is checked again.
- A name that resolves to a loopback, private, link-local or reserved address is refused. This keeps an extension away from the core API, which trusts the local machine, and from the devices of the home network.
- System proxy settings are ignored, because a proxy would resolve names out of reach of that check.
- Time, size and number of requests are limited per call.

The HTTP function built into Extism, behind `fetch` and `Http.request` in the JavaScript runtime, sends nothing: the core links its own in its place, which answers status 403. No host is allowed to the built-in one either.

## Runtime

Each extension runs in its own Extism plugin instance, a WebAssembly module hosted by the core. Calls to one extension run one at a time. WASI is enabled, without any directory, environment variable or socket.

| Limit | Default |
|---|---|
| Duration of a call | 30 seconds |
| Memory | 64 MiB |
| HTTP requests per call | 10 |
| Duration of one request | 10 seconds |
| Size of one response | 4 MiB |
| Log messages per call | 100 |
| Size of one log message | 4 KiB |

What an extension logs goes to the log of the core with its id, one line per message. The core links its own functions in place of the log functions of Extism, so that each message is bounded and attributed.

Extism variables are disabled. `var_set` returns nothing, so it cannot answer with an error: the core stores nothing and fails the call once it has returned. The extension stays loaded.

A trap, a timeout or a refused memory allocation stops the extension: its instance is freed and later calls fail. The core and the other extensions keep running.

The Extism timeout interrupts WebAssembly code only. A module waiting inside a WASI call, such as a sleep, ignores it, so each call runs on its own thread and the core stops waiting one second after the timeout. The abandoned thread and the memory of the module are freed if the call ever returns.

A stopped extension stays so until the core restarts. Restarting it with a delay, disabling it after repeated failures, the `extension.crashed` and `extensions.changed` events, and installing or removing extensions at runtime are not built yet.

## UI contributions

Extensions never ship UI code. Widgets and settings are declarative:

- **Widgets** return a tree of a small set of components (row, column, card, text, image, button, progress, list). The Flutter clients render it with the active theme, focus navigation and screen reader semantics.
- **Settings** are a JSON Schema subset. Clients generate the form.

Because the host renders everything, every extension inherits the accessibility and theming of the product.

## Authoring and debugging

The SDK and its commands are not built yet. Until then an extension is written in TypeScript against the [Extism JavaScript PDK](https://github.com/extism/js-pdk), bundled with esbuild and compiled with `extism-js`. `scripts/extensions.sh build` downloads pinned compilers into `extensions/.tools`, checks their SHA-256, and writes each package to `extensions/<name>/dist/<name>.offx`.

With the SDK, authors write TypeScript against `@offscreen/sdk` and never deal with WebAssembly or Extism directly. The SDK runs on QuickJS inside the sandbox, so Node and browser APIs are unavailable: network, storage and every other capability go through the SDK.

| Command | Effect |
|---|---|
| `npx offscreen build` | Compiles the extension to WebAssembly with source maps and packages the `.offx` file. |
| `npx offscreen dev` | Runs the extension in Node, connected to a core started in development mode. Host calls reach the real core, which still enforces the manifest permissions. Breakpoints work in the original TypeScript and the extension reloads on save. |
| `npx offscreen test` | Runs the author's tests against a mocked core, first in Node, then against the WebAssembly build to catch differences between Node and QuickJS. |

In production, traps and uncaught errors are logged by the core with the extension id and a stack trace mapped back to the TypeScript sources. `log.debug` and `log.error` from the SDK write to the same logs.

## Distribution

Users install an extension from a file or from a catalog. A catalog is an index file listing packages, versions, checksums and permissions. The product ships with a local catalog of the extensions maintained in this repository.

## Preinstalled extensions

| Extension | Type | Notes |
|---|---|---|
| TMDB | metadata | Movies and series. The user enters their own API key in the first-launch wizard. |
| MusicBrainz + Cover Art Archive | metadata | Music. No key, identified user agent, one request per second. |
| LRCLIB | metadata | Plain and synchronized lyrics. |

## Delivered extensions

| Extension | Type |
|---|---|
| Internet Archive and Blender open movies | source |
| TVmaze | metadata |
| Sleep timer | service, widget |
