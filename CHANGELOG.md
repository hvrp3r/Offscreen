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

### Fixed

- Rescans no longer report every file as modified on machines outside UTC.
- Scanning a missing local folder now fails instead of emptying its library.
- Moved and renamed files are now detected as moves, so their history is kept.
