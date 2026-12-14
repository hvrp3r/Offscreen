# Control API

> Status: draft. The full reference is generated from the OpenAPI document.

## Transport

| Channel | Use |
|---|---|
| `http://localhost:8420/api/v1/...` | Commands and queries (REST, JSON) from the machine of the core |
| `https://<host>:8421/api/v1/...` | The same from other machines, when the core is [shared](deployment.md) |
| `ws://localhost:8420/api/v1/events`, `wss://<host>:8421/api/v1/events` | WebSocket of the [players and remotes](#players-and-remotes) |
| `GET /api/v1/stream/{fileId}` | Media streaming with range requests |

The certificate is self-signed, generated at the first shared start. Clients pin its SHA-256 fingerprint during pairing.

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

## Players and remotes

A player, such as the TV client, keeps a WebSocket open on `/api/v1/events` and registers as a renderer. A remote, such as the mobile app, sends commands with `POST` requests and follows the players on the same WebSocket. The core relays between them: a phone never talks to the TV directly, so both only need to reach the core.

Both paths follow the [access rules](#access). Revoking a device closes its connections.

### Messages

WebSocket messages are JSON text with one envelope. The core gives each message an `id`; clients may leave it out.

```json
{ "type": "playback.state", "id": "0192f6e4-…", "payload": { } }
```

Sent by a player:

| Type | Payload | Effect |
|---|---|---|
| `renderer.register` | `name` | The connection is a renderer until it closes |
| `renderer.state` | The [state](#state) | Relayed to the remotes. A change to `ended` starts the next item of the queue |

Sent by the core:

| Type | To | Payload |
|---|---|---|
| `renderers` | Remotes, on connection and when a player comes or goes | `renderers`: each with `id`, `name`, `state` and `queue` |
| `renderer.registered` | The player that registered | `rendererId` |
| `playback.state` | Remotes | `rendererId`, `state` |
| `queue.changed` | Remotes | `rendererId`, `items`: the whole queue |
| `command` | One player | A [command](#commands) |

A message of an unknown type is ignored, on both sides. The core accepts 32 connections and messages of 64 KiB, and closes a connection that does not keep up.

A player registers, then reports what it does:

```json
{ "type": "renderer.register", "payload": { "name": "Living room TV" } }
```

```json
{
  "type": "renderer.state",
  "payload": {
    "status": "playing",
    "title": "Sintel",
    "positionMs": 61000,
    "durationMs": 888000,
    "volume": 80,
    "audioTracks": [{ "id": "1", "language": "eng" }],
    "subtitleTracks": [{ "id": "1", "title": "Signs", "language": "fre" }],
    "audioTrack": "1",
    "subtitleTrack": "no"
  }
}
```

### State

| Field | Value |
|---|---|
| `status` | `idle`, `playing`, `paused`, `buffering`, `ended` or `error` |
| `title` | What plays, absent when idle |
| `positionMs`, `durationMs` | Milliseconds |
| `volume` | From 0 to 100 |
| `audioTracks`, `subtitleTracks` | Each with `id`, and `title` and `language` when the file names them |
| `audioTrack`, `subtitleTrack` | Ids of the tracks in use; `no` for no subtitles |

The TV client sends its state when something changes, and the position at most once per second.

### Commands

| Endpoint | Returns |
|---|---|
| `GET /api/v1/renderers` | The players, as in the `renderers` message |
| `POST /api/v1/renderers/{id}/commands` | `202` once the command is passed to the player |

The player receives the same object in a `command` message.

| Command | Fields | Effect |
|---|---|---|
| `play`, `pause`, `playPause`, `stop` | | Controls what plays |
| `seek` | `positionMs` | Goes to a position |
| `seekBy` | `offsetMs`, negative to go back | Moves from the current position |
| `volume` | `volume`, from 0 to 100 | Sets the volume |
| `volumeBy` | `volume`, from -100 to 100 | Raises or lowers it |
| `navigate` | `key`: `up`, `down`, `left`, `right`, `select` or `back` | Moves in the interface, as the keys of a TV remote |
| `audioTrack` | `trackId` | Changes the audio track |
| `subtitleTrack` | `trackId`, `no` for none | Changes the subtitles |
| `open` | `item` | Plays an [item](#items) now |
| `next` | | Plays the first item of the queue. The core answers it itself, so the player only receives an `open` |

```json
{ "command": "seekBy", "offsetMs": -10000 }
```

```json
{ "command": "open", "item": { "movieId": 1 } }
```

### Items

An item names exactly one thing to play:

| Field | Item |
|---|---|
| `movieId`, and optionally `versionId` | A [film](#films) of the library. Without a version, the player takes the preferred one |
| `url` | A video file or stream on the web, `https` only, 2048 characters at most. A web page that embeds a video does not play |
| `mediaId` | A file [sent by a device](#send-to-tv) |

The core sets the `title` of what it passes on: the title of the film, or the name of the sent file. A link keeps the `title` given with it, and takes the end of its address otherwise. A player accepts no other address scheme, since the playback engine also opens local files.

### Queue

The core keeps one queue per player, of 100 items at most, for as long as the player stays connected. Its next item starts when the player reports `ended`, in place of the next episode the TV client would offer.

| Endpoint | Effect |
|---|---|
| `POST /api/v1/renderers/{id}/queue` with an item | Adds it at the end. `201` with the entry, `id` and `item` |
| `POST /api/v1/renderers/{id}/queue/{entryId}/move` with `position` | Moves an entry to a place counted from 0 |
| `DELETE /api/v1/renderers/{id}/queue/{entryId}` | Removes it |
| `DELETE /api/v1/renderers/{id}/queue` | Empties the queue |

### Send to TV

The mobile app is a target of the Android share menu, for a video link or a piece of music. It sends nothing before the user confirms.

| Endpoint | Effect |
|---|---|
| `POST /api/v1/shared-media?name=Song.mp3` with the file as body | Keeps a music file. `201` with `id`, `name` and `size` |
| `GET /api/v1/shared-media/{id}` | Streams it, with range requests |

The name must have the extension of an audio format, and the file is 200 MiB at most. The core keeps the last ten files, until its next start.

```json
{ "command": "open", "item": { "url": "https://example.org/film.mp4" } }
```

### Errors

| Code | Status | Meaning |
|---|---|---|
| `invalidCommand` | 400 | A command, field or item is missing or out of range |
| `noRenderer` | 404 | This player is not connected |
| `unknownItem` | 404 | No film, version or sent file has this id |
| `noEntry` | 404 | The queue no longer holds this entry |
| `queueEmpty` | 409 | `next` with nothing waiting |
| `queueFull` | 409 | The queue holds 100 items |
| `unsupportedMedia` | 415 | The sent file is not music |
| `tooLarge` | 413 | The sent file is too large |

## Resources

The areas the API is meant to cover. Profiles, shuffle, repeat, `previous`, `home`, `menu` and subtitle style are not part of the API yet, nor is renaming a device.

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
| Devices | list, revoke, rename |

## Events

The events of the players are [listed above](#messages). `library.changed`, `source.availability`, `extensions.changed`, `extension.crashed`, `profile.changed` and `notification` are not implemented yet.
