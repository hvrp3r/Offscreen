# Writing extensions

An extension adds content to Offscreen without changing the core. It is a single `.offx` file that holds a manifest and a WebAssembly module. The core runs the module in a sandbox and treats it as untrusted: an extension reaches only what its manifest asks for and the person running the core grants.

This guide describes what the core does today. Extension API 1.0 runs one kind of extension, the **content source**: a catalog of films that are listed in the library and streamed over HTTPS.

| Page | Content |
|---|---|
| [Tutorial](tutorial.md) | Build a content source from an empty folder, then run it |
| [Package and manifest](package.md) | Files of a package, manifest fields, permissions, building |
| [API](api.md) | Functions to export, host functions, JavaScript runtime |
| [Isolation, limits and lifecycle](runtime.md) | Sandbox, limits, loading, errors, debugging |
| [Publishing](publishing.md) | Handing a package to people, or contributing it |

Offscreen ships one extension, [Free films](https://github.com/hvrp3r/Offscreen/tree/main/extensions/internet-archive), which is a complete example.

## Not built yet

The design of Offscreen includes the following. None of it exists today, so an extension cannot rely on it.

| Planned | Today |
|---|---|
| Installing, updating and removing extensions from the interface | Files are copied by hand and read when the core starts |
| A screen showing the requested permissions for consent | Grants are written in the configuration of the core |
| A catalog of extensions and signed packages | A package is a plain file without a signature |
| `metadata`, `widget`, `service` and `theme` extensions | The manifest accepts these types, and the core loads none of them |
| The `library.read`, `library.write`, `playback.read`, `playback.control`, `profile.read`, `storage`, `ui.home` and `notifications` permissions | The manifest accepts `network` only |
| Settings chosen by the user, such as an API key, and event subscriptions | No manifest field and no host function |
| Translations and icons shipped in a package | Ignored: titles and descriptions are shown as the extension writes them |
| The `@offscreen/sdk` package and the `npx offscreen build`, `dev` and `test` commands | Extensions use the Extism JavaScript PDK directly, without a development mode or source maps |
| Restarting a stopped extension, disabling one that keeps failing, and telling clients | A stopped extension stays stopped until the core restarts |
| Recognizing that a film of a source and a local file are the same film | Each item of a source is listed as a film of its own |
