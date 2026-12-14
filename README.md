# Offscreen

[![Release](https://github.com/hvrp3r/Offscreen/actions/workflows/release.yml/badge.svg?branch=main)](https://github.com/hvrp3r/Offscreen/actions/workflows/release.yml)

Offscreen is a free and open source media center. It organizes your movies, series, music and podcasts from local folders and network shares, enriches them with posters, summaries and cast, plays them on a TV-friendly interface, and is controlled from your phone.

> Offscreen is in early development. The sections below describe what is available today.

## Features

- Living-room interface navigable with arrows, Enter and Back
- Local folders and network shares
- Automatic recognition and metadata enrichment, usable offline
- Profiles with history, favorites, progress and parental control
- Extensions running in a sandbox, with permissions approved by the user
- Interchangeable themes
- Android remote with automatic discovery and secure pairing

## Installing

Download a build from the [releases](https://github.com/hvrp3r/Offscreen/releases):

- the [development build](https://github.com/hvrp3r/Offscreen/releases/tag/continuous) is the latest state of `main`, replaced on each change, and is not a stable version;
- versioned releases are tagged `vMAJOR.MINOR.PATCH`.

`SHA256SUMS` lists the checksum of each file.

| Platform | File | Contains | Requires |
|---|---|---|---|
| Linux x64 | `offscreen_<version>_amd64.deb` | TV client and core | Ubuntu 24.04, Debian 13 or newer |
| Windows x64 | `offscreen-<version>-windows-x64-setup.exe` | TV client and core | Windows 10 or newer |
| Android | `offscreen-<version>-android.apk` | Mobile remote | Android 7 or newer |
| Linux or Windows server | `offscreen-core-<version>-<platform>` archive | Core only | Same systems as above |

Install the Linux package with `sudo apt install ./offscreen_<version>_amd64.deb`, then run `offscreen`. At first launch the TV client asks whether to use this computer, where it starts the core by itself, or a server on the network. The Windows installer is not code-signed, so Windows asks for confirmation before running it. If Android refuses to update the app, uninstall it first: an APK built without the [signing key](docs/technical/releases.md#android-signing) of the project cannot replace another one.

To share a core with other machines, see [deployment modes](docs/technical/deployment.md).

## Repository

| Folder | Content |
|---|---|
| [`clients/`](clients/) | Flutter workspace: TV client, mobile app and shared packages |
| [`core/`](core/) | Headless core service (.NET) |
| [`docs/`](docs/) | Architecture book, technical reference and documentation tooling |
| [`scripts/`](scripts/) | Development scripts |

The full layout planned for the project is described in [docs/technical/repository-layout.md](docs/technical/repository-layout.md).

## Getting started

One command installs what is missing, downloads the sample library (about 820 MB) and launches the media center. On first launch, choose **This computer**.

Linux (Ubuntu 24.04 or Debian 13; the only prerequisite is Git):

```bash
git clone https://github.com/hvrp3r/Offscreen.git
cd Offscreen
scripts/dev.sh start
```

Windows 10 or 11, in PowerShell (prerequisites: [Git](https://git-scm.com/) and [Developer Mode](https://learn.microsoft.com/en-us/windows/apps/get-started/enable-your-device-for-development)):

```powershell
git clone https://github.com/hvrp3r/Offscreen.git
cd Offscreen
powershell -ExecutionPolicy Bypass -File scripts\dev.ps1 start
```

One command runs every test:

```bash
scripts/dev.sh test
```

```powershell
powershell -ExecutionPolicy Bypass -File scripts\dev.ps1 test
```

The [getting started guide](docs/getting-started.md) covers running a single test, the mobile app on an emulator and where things are.

## Running the core

```bash
dotnet run --project core/src/Offscreen.Host
```

The core listens on port 8420, on this machine only unless started with `-- --Server:Listen=Network`. Check that it runs with http://localhost:8420/api/v1/health. A shared core also serves HTTPS on port 8421, to paired devices only: see [pairing](docs/technical/deployment.md#pairing-a-device). Settings can be overridden with environment variables or a `.env` file, as described in [.env.example](.env.example).

## Running the clients

```bash
cd clients/apps/tv
flutter run -d windows
```

Use `-d linux` on Linux. Desktop builds need the platform toolchain listed by `flutter doctor`.

```bash
scripts/clients.sh test
```

Runs the tests of every app and package. `scripts/clients.sh analyze` and `scripts/clients.sh format --check` run the analyzer and the formatter.

## Documentation

The documentation is published at https://hvrp3r.github.io/Offscreen/, in English and French.

Build every language and serve the documentation on http://localhost:3000, with [Docker](https://www.docker.com/):

```bash
scripts/docs.sh serve
```

- [Architecture](docs/src/architecture.md)
- [Architecture decisions](docs/src/adr/README.md)
- [Writing extensions](docs/src/extensions/README.md)
- [Technical reference](docs/technical/)

## Contributing

Read the [contribution guide](CONTRIBUTING.md) and the [code of conduct](CODE_OF_CONDUCT.md). The roadmap and open tasks are in the [project board](https://github.com/users/hvrp3r/projects/5).

## Use of AI

[Claude Code](https://www.anthropic.com/claude-code), Anthropic's coding assistant, is used to help write code, tests and documentation.

AI-assisted changes follow the same rules as any other change: they go through a pull request, are reviewed, and must be covered by tests.

## License

Offscreen is licensed under the [GNU Affero General Public License v3.0 or later](LICENSE).
