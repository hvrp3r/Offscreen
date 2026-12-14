# Control API

> Status: draft. The full reference is generated from the OpenAPI document.

## Transport

| Channel | Use |
|---|---|
| `http://localhost:8420/api/v1/...` | Commands and queries (REST, JSON) from the machine of the core |
| `https://<host>:8421/api/v1/...` | The same from other machines, when the core is [shared](deployment.md) |
| `wss://<host>:8421/api/v1/events` | Real-time events and renderer commands (not implemented yet) |
| `GET /api/v1/stream/{fileId}` | Media streaming with range requests |

The certificate is self-signed, generated at the first shared start. Clients pin its SHA-256 fingerprint during pairing.

WebSocket messages share one envelope:

```json
{ "type": "playback.state", "id": "0192f6e4-…", "payload": { } }
```

## Access

| Caller | Allowed |
|---|---|
| Same machine as the core | Everything, without a token |
| Paired device (`Authorization: Bearer <token>`) | Everything except managing devices and pairing codes (`403`) |
| Anyone else | `GET /api/v1/health` and `POST /api/v1/pairing`; the rest answers `401` with code `unpaired` |

`GET /api/v1/health` returns `status`, `version`, `id`, `name`, `local` (the caller is on the machine of the core) and `authorized` (the caller may use the library).

## Discovery

A shared core announces `_offscreen._tcp` over mDNS, with TXT records `id`, `name`, `version` and `fp` (certificate fingerprint). Clients list the servers that answer, and can also connect to a typed address. Anyone on the network can announce anything, so the announcement only helps to find a server: pairing decides whether to trust it.

## Pairing

| Endpoint | Caller | Effect |
|---|---|---|
| `POST /api/v1/pairing/code` | this machine | Creates a code, returned with a link and its QR code. Replaces the previous one |
| `DELETE /api/v1/pairing/code` | this machine | Cancels it |
| `GET /api/v1/pairing` | this machine | Sharing state, addresses, security code and current code |
| `POST /api/v1/pairing` with `code`, `name`, `platform` | anyone | Returns `201` with `deviceId` and `token`, or `wrongCode` (`403`), `noCode` (`409`) |
| `GET /api/v1/devices`, `DELETE /api/v1/devices/{id}` | this machine | Lists and revokes devices |

A code has six digits, lasts two minutes, works once and is canceled after five wrong guesses. The token has 256 random bits and is stored hashed.

The QR code holds a link for the mobile app:

```text
offscreen://pair?name=<name>&port=8421&fp=<fingerprint>&code=<code>&host=<address>[&host=<address>]
```

## Content sources

A content source is a catalog the library does not own, provided by a [bundled extension](extensions.md#bundled-extensions).

| Endpoint | Returns |
|---|---|
| `GET /api/v1/content` | The sources, with `id` and `name` |
| `GET /api/v1/content/{sourceId}/collections` | Collections with `id`, `title` and `description` |
| `GET /api/v1/content/{sourceId}/collections/{collectionId}/items?cursor=` | `items` and `nextCursor`, absent or null on the last page |
| `GET /api/v1/content/{sourceId}/items/{itemId}/media` | `url`, always `https`, and `mimeType` |

An item has an `id`, a `title` and a `license` (`name` and `url`), and may have a `year`, a `credit`, an `overview`, a `durationSeconds`, a `posterUrl` and a `pageUrl`. The player and the clients fetch media and posters from those addresses directly, not through the core.

The items of these collections are also [films of the library](unified-library.md#content-sources-in-the-library).

Errors are problem details with an `error` code:

| Code | Status | Meaning |
|---|---|---|
| `notFound` | 404 | No source has this id |
| `sourceFailed` | 502 | The source reported a failure, such as an unreachable service, and can be asked again |
| `sourceInvalid` | 502 | The source answered something the contract does not allow |
| `sourceStopped` | 503 | The source crashed or exceeded a limit, and stays stopped until the core restarts |

## Films

| Endpoint | Returns |
|---|---|
| `GET /api/v1/library/movies` | The films with at least one version: `id`, `title`, `year`, `runtimeMinutes`, `posterPath`, `posterUrl`, and `license` when no file is a version |
| `GET /api/v1/library/movies/{id}` | The film with its `versions` and `preferredVersionId` |
| `POST /api/v1/library/movies/{id}/versions/{versionId}/used` | Records the version being played, preferred the next time. `404` when the film has no such version |

A version has an `id`, the name of its `source`, `available`, and either `file` (`id` to [stream](playback.md#streaming), `name`, `size`) or `content` (`sourceId` and `itemId` to resolve, `licenseName`, `licenseUrl`, `credit`, `pageUrl`). `preferredVersionId` is null when no version can be played.

## Series and music

| Endpoint | Returns |
|---|---|
| `GET /api/v1/library/series` | The series: `id`, `title`, `year`, `posterPath` |
| `GET /api/v1/library/series/{id}` | The series with its `seasons` (`number`, `title`) and their `episodes` (`id`, `number`, `title`, `overview`, `runtimeMinutes`, `fileId`) |
| `GET /api/v1/library/albums` | The albums: `id`, `title`, `year`, `coverPath` |
| `GET /api/v1/library/albums/{id}` | The album with `artistId`, `artist` and its `tracks` |
| `GET /api/v1/library/artists` | The artists: `id`, `name` |
| `GET /api/v1/library/artists/{id}` | The artist with their `albums` and all their `tracks`, album by album |
| `GET /api/v1/library/loose-tracks` | The tracks of no album |

A track has an `id`, a `title`, `discNumber`, `trackNumber`, `durationMs`, `fileId`, and the names of its `artist` and `album`. `fileId` is what to [stream](playback.md#streaming). Only what has a file is listed, and an unknown `id` answers `404`. Seasons come in watching order, with the specials (season 0) last.

## Resources

| Area | Examples |
|---|---|
| Library | browse, search, filter, item details, fix a recognition |
| Profiles | list, select with PIN, preferences |
| Renderers | list renderers, play on a renderer, current state |
| Playback | play, pause, seek, stop, next, previous, tracks, subtitle style, volume |
| Queue | read, add, move, remove, clear, shuffle, repeat |
| Navigation | `up`, `down`, `left`, `right`, `select`, `back`, `home`, `menu`, forwarded to the renderer |
| Send to TV | play a compatible URL or upload a music file from the phone |
| Sources | add, test, discover, rescan |
| Content sources | list sources, collections and items, resolve a playable URL |
| Extensions | catalog, install, update, configure, enable, disable, uninstall |
| Devices | list, revoke, rename (not implemented yet) |

## Events

`playback.state`, `playback.progress`, `queue.changed`, `library.changed`, `source.availability`, `extensions.changed`, `extension.crashed`, `profile.changed`, `notification`.
