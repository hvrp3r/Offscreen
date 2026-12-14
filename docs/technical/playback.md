# Playback

> Status: draft.

## Where playback happens

Playback runs inside a renderer client, never in the core and never in a browser's built-in media element. The core streams bytes and orchestrates.

## Streaming

The core serves every file through `GET /api/v1/stream/{fileId}` with HTTP range requests. From the machine of the core it needs no credential. From another machine, the player sends the device token in the `Authorization` header over HTTPS, so the URL carries no secret.

Streaming through the core in every mode means:

- clients never receive share credentials;
- local, SMB and future sources behave identically for players;
- on-the-fly transcoding can later be added behind the same endpoint.

External subtitles are served the same way.

A film can have several [versions](unified-library.md#choosing-the-source). Media of a [content source](control-api.md#content-sources) is the exception to this rule: the player reads it from the `https` address the source resolved. The core has nothing to hide or convert there, and relaying it would only cost bandwidth on the machine of the core.

## Certificate verification

libmpv verifies nothing by default. The player turns verification on for every media, and a server that fails it receives no request.

| Media | Authorities trusted | Name expected |
|---|---|---|
| Served by a shared core | The pinned certificate, and no other | The one written in that certificate (`offscreen`) |
| Any other `https` address, such as a content source | Those of the system | The host of the address |

The TLS library differs between the builds of libmpv, and does not always read the store of the system, so the player names the authorities:

| Platform | libmpv and its TLS library | Authorities of public servers |
|---|---|---|
| Windows | Bundled by media_kit, Mbed TLS | The trusted root store of Windows, written to a temporary file at each playback |
| Linux | From the distribution, GnuTLS or OpenSSL | The certificate bundle of the distribution |
| Android, macOS | Bundled by media_kit | None yet, so a public server should be refused. No Offscreen client plays media there today |

No list of authorities ships with Offscreen: there is nothing to license or to keep up to date, and authorities installed on the machine, such as those of a filtering proxy, apply.

Limits:

- An `https` address that names its server by IP is refused, because Mbed TLS checks no name for one.
- Windows downloads some roots only when it first needs them. A server whose root is not in the store yet is refused.
- On Windows, only roots with an RSA or ECDSA signature (SHA-1 or SHA-2) and an RSA or NIST curve key are written: FFmpeg refuses the whole file if Mbed TLS cannot read one of them. The restrictions Windows puts on a root are not applied.
- On Linux, an FFmpeg built on OpenSSL may not compare the name in the certificate with the host: the 6.1 release does not.
- Revocation is not checked.

libmpv opens the authority files by their UTF-8 path. The Windows runner declares that code page in its manifest, otherwise a user name with accented letters would make every server fail.

`apps/tv/integration_test/playback_test.dart` covers these rules with servers it starts itself. From `clients/apps/tv`:

```bash
flutter test integration_test/playback_test.dart -d windows
```

## Player contract

`offscreen_player` defines the contract every player implements:

| Group | Operations and events |
|---|---|
| Lifecycle | `open(url, options)`, `close()`, `state` stream |
| Transport | play, pause, seek, rate, stop |
| Tracks | list audio, subtitle and video tracks; select; add external subtitle |
| Subtitles | size, color, background, position, delay |
| Audio | volume, mute, audio delay |
| Reporting | position, duration, buffering, errors, end of media |

The default implementation uses media_kit, which embeds libmpv and supports hardware decoding.

## Behaviors

| Behavior | Rule |
|---|---|
| Resume | Progress is saved every 10 seconds, on pause and on stop. An item counts as watched beyond 90 % or when the credits start. |
| Next episode | At the end of an episode, the next one starts after a 10 second countdown that Back or Cancel stops. A season is followed by the next one; specials are not chained with the regular seasons. |
| Music | The tracks of the list played form a queue, with shuffle and with repeat of the queue or of one track. This queue lives in the renderer and ends when its screen is left. It is not the [queue of the control API](control-api.md#queue), which holds what remotes add: the core starts the next item of that one only once the music queue is over. |
| Podcasts | Episodes stream from their feed or play from a downloaded copy stored as a local source. |
| Accessibility | Subtitle style and audio description tracks follow the profile preferences. |
