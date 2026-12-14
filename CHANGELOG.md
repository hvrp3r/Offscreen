# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Architecture documentation and decision records, in English and French.
- Technical reference for the data model, media library, playback, extensions, themes and control API.
- Repository essentials: license, contribution guide, code of conduct.
- Issue forms for bugs, features and tasks, and a pull request template.
- Documentation published to GitHub Pages in English and French.
- Core service skeleton with a health endpoint, layered configuration and structured logging.
- Flutter workspace with the TV client, the mobile app and shared packages, translated to English and French.
- Media streaming endpoint with range requests for local and SMB files.
- SMB source provider: address validation, reachability and credential checks, recursive scan and seekable reads.
- Share credentials kept in an encrypted secret store, protected by DPAPI on Windows and a user-only key file elsewhere.
- Movie detail endpoint exposing the file to stream, and a movie detail screen on TV and mobile.
- TV player with clickable progress bar, play, seek, mute, volume buttons and a title bar that auto-hide during playback.
- Inter font bundled with the shared design system.
- The TV client plays library movies, local or SMB, through the streaming endpoint.
- Sources screen on TV to add, test, scan and remove local folders and SMB shares, with a share picker, usable with a remote.
- Endpoints to test a source without saving it and to list the shares of an SMB server.
- Linux package, Windows installer, Android APK and standalone core archives, attached to each GitHub release.
- Extension host in the core: WebAssembly sandbox with time and memory limits, `.offx` packages with a validated manifest, network access limited to the hosts each extension declares, and the console output of extensions in the core log.
- Content source extension for Blender open movies and public domain films from the Internet Archive, with the license of each film.
- The core loads the extensions bundled with it and serves their collections, items and playable media in the control API.
- Extension developer guide in the documentation, in English and French, with a tutorial that builds a content source.
- The films of the content sources are listed in the library with their poster and license, and played from the Internet Archive.
- The TV client verifies the certificate of a film's server before it plays from an external HTTPS address.
- A film can have several versions, listed on its title page with their source: one press plays the preferred one.
- Development pre-release with the same packages, replaced on each change to `main`.
- Choice between the core of this computer and a server on the network, asked at first launch and changed from the settings; the mobile app asks for the server address.
- The TV client starts the bundled core without a window when none runs, and stops it on exit.
- Error screen with retry and server change when the core cannot be reached or started.
- `Server:Listen` setting to share a standalone core on the network, and an Offscreen Server shortcut on Windows.
- The health endpoint tells whether the caller is on the same machine as the core.
- Device pairing with a six-digit code or a QR code, per-device tokens stored hashed, and revocation.
- HTTPS for shared cores with a self-signed certificate that clients pin, including during playback.
- TV screen to let other devices in, pair them and revoke them, off by default.
- Web page to set up and pair a server that has no screen, protected by an administration password.
- Shared cores are announced on the network with mDNS, and both apps list the servers they find.
- Sample library of freely licensed films, series, music and podcasts, installed with one command, with a recognition check.
- Series with their seasons and episodes, albums with their tracks, and artists, in the control API and on the TV client.
- The TV client plays episodes, and offers the next one after a countdown that can be canceled.
- Music player on TV with a queue, shuffle and repeat.
- Control API for players and remotes: paired devices follow the TV over a WebSocket and send it commands.
- Phone remote with a directional pad, OK and Back, play and pause, seek, volume, the title playing with its progress, and audio and subtitle tracks.
- Films of the library started on the TV from the phone, with a queue to reorder, and links and music sent to the TV from the share menu of Android.

### Changed

- The core only listens on the local machine unless `Server:Listen` is `Network`.
- A device on another machine must be paired to use the library; a paired one can play media and manage sources.
- The movie detail endpoint lists the versions of a film instead of a single file.
- The mobile app shows the license of the films that come from a content source.

### Fixed

- Rescans no longer report every file as modified on machines outside UTC.
- Scanning a missing local folder now fails instead of emptying its library.
- Moved and renamed files are now detected as moves, so their history is kept.
- Media of a removed source or deleted file no longer stays listed in the library.
- Scanning no longer fails on an episode that was previously removed, or present twice.
- The right arrow no longer sends the focus from the TV navigation rail to an invisible target.
- A library that cannot be fetched is no longer shown as empty.
- A core that fails to start exits instead of opening a Windows error dialog.
- Recognition handles more file names: years after underscores, at the end of a name or before 1900, titles given by the folder, `1x03` episodes, release tags, periods inside titles, disc folders and loose tracks.
- `.ogv` videos are added to the library.
- Disc numbers are read from file and folder names, so the tracks of a multi-disc album keep their order.
- Scanning no longer adds an empty series or album for each episode or track after the first.
- The up and down arrows no longer move the focus from a TV screen to the navigation rail.
- On Windows, the TV client can play from a shared core when the user name has accented letters.
