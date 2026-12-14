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
- Media streaming endpoint with range requests for local and SMB files, limited to the local machine until devices can be paired.
- SMB source provider: address validation, reachability and credential checks, recursive scan and seekable reads.
- Share credentials kept in an encrypted secret store, protected by DPAPI on Windows and a user-only key file elsewhere.
- Movie detail endpoint exposing the file to stream, and a movie detail screen on TV and mobile.
- TV player with clickable progress bar, play, seek, mute, volume buttons and a title bar that auto-hide during playback.
- Inter font bundled with the shared design system.
- The TV client plays library movies, local or SMB, through the streaming endpoint.
- Sources screen on TV to add, test, scan and remove local folders and SMB shares, with a share picker, usable with a remote.
- Endpoints to test a source without saving it and to list the shares of an SMB server, limited to the local machine.
- Linux package, Windows installer, Android APK and standalone core archives, attached to each GitHub release.
- Extension host in the core: WebAssembly sandbox with time and memory limits, `.offx` packages with a validated manifest, and network access limited to the hosts each extension declares.
- Content source extension for Blender open movies and public domain films from the Internet Archive, with the license of each film. Clients cannot browse it yet.

### Fixed

- Rescans no longer report every file as modified on machines outside UTC.
- Scanning a missing local folder now fails instead of emptying its library.
- Moved and renamed files are now detected as moves, so their history is kept.
- Media of a removed source or deleted file no longer stays listed in the library.
- Scanning no longer fails on an episode that was previously removed, or present twice.
- The right arrow no longer sends the focus from the TV navigation rail to an invisible target.
