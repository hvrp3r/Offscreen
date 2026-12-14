# Getting started

The [README](../README.md#getting-started) gives the two commands: one launches the media center on the sample library, one runs every test. This page covers what comes next.

## What the commands do

`start` installs what is missing, builds the extensions, the core and the TV client, and launches the app. Meanwhile it downloads the [sample library](technical/sample-library.md) into `samples/media` and adds it to the core. The download does not delay the launch: Wikimedia can make it wait several minutes, and the remaining files appear in the library once it ends (progress in `samples/data/download.log`). `test` builds the extensions, then runs the tests of the core and of the clients, and reports both even when the first one fails. Both can be run again: what is already there is kept.

| Installed when missing | Linux | Windows |
|---|---|---|
| Git, Python | apt, with `sudo` | winget |
| Node.js, to build the extensions | apt, with `sudo` | winget |
| C++ toolchain and libraries of the TV client | apt, with `sudo` | Visual Studio Build Tools, with winget |
| .NET SDK of [`global.json`](../global.json) | `~/.offscreen-dev/dotnet` | `%USERPROFILE%\.offscreen-dev\dotnet` |
| Flutter of the [CI](../.github/actions/setup-flutter/action.yml) | `~/.offscreen-dev/flutter` | `%USERPROFILE%\.offscreen-dev\flutter` |

The core started by `start` keeps its database and its log in `samples/data`, so the library of an installed Offscreen is left untouched. Delete that folder to start from an empty library. It stops with the app.

The tests of the SMB provider run a Samba container. They are skipped without [Docker](https://www.docker.com/).

## Using the SDKs directly

The commands below need `dotnet` and `flutter`. If the setup installed them, add them to the current terminal.

Linux:

```bash
export PATH="$HOME/.offscreen-dev/dotnet:$HOME/.offscreen-dev/flutter/bin:$PATH"
export DOTNET_ROOT="$HOME/.offscreen-dev/dotnet"
```

Windows:

```powershell
$env:Path = "$HOME\.offscreen-dev\dotnet;$HOME\.offscreen-dev\flutter\bin;$env:Path"
$env:DOTNET_ROOT = "$HOME\.offscreen-dev\dotnet"
```

Skip `DOTNET_ROOT` if you already had the right .NET SDK.

## Running a single test

In the core, by method or by class, with `*` as a wildcard:

```bash
dotnet test --project core/tests/Offscreen.Application.Tests --filter-method "*Recognize_Movie_WithYear"
dotnet test --project core/tests/Offscreen.Application.Tests --filter-class "*FilenameRecognizerTests"
```

The tests in `core/tests/Offscreen.Extensions.Tests` need the packages: run `scripts/extensions.sh build` once, or they are skipped.

In a client, from the folder of the app or package, by file and optionally by name:

```bash
cd clients/apps/tv
flutter test test/home_screen_test.dart
flutter test test/home_screen_test.dart --plain-name "shows hero banner"
```

If Dart reports missing translations, run `scripts/clients.sh get` once. On Windows, run the `scripts/*.sh` files in Git Bash.

## Running the mobile app on an emulator

The commands above do not install the Android tools.

1. Install [Android Studio](https://developer.android.com/studio). In **SDK Manager > SDK Tools**, add **Android SDK Command-line Tools**.
2. Accept the Android licenses: `flutter doctor --android-licenses`.
3. In **Device Manager**, create a phone with a recent system image. On Linux, the emulator needs [KVM](https://developer.android.com/studio/run/emulator-acceleration#vm-linux).
4. Start the media center with the `start` command and leave it running.
5. In a second terminal:

```bash
flutter emulators --launch <id listed by "flutter emulators">
cd clients/apps/mobile
flutter run
```

If several devices are connected, `flutter run` asks which one to use.

In the app, enter `http://10.0.2.2:8420` as the server address: `10.0.2.2` is the computer seen from the emulator. The `http://` matters, as an address without it is taken as HTTPS. The core treats the emulator as this computer, so no pairing is needed. To try [pairing](technical/deployment.md#pairing-a-device), use a real phone on the same network.

## Where things are

| To change | Look in |
|---|---|
| Recognition of file names | `core/src/Offscreen.Application/Scanning/FilenameRecognizer.cs`, tested by `core/tests/Offscreen.Application.Tests/Scanning` |
| Extensions bundled with the core | `extensions/`, one folder each, see [writing extensions](src/extensions/README.md) |
| The sandbox that runs them | `core/src/Offscreen.Extensions`, described in [extensions.md](technical/extensions.md) |
| The control API | `core/src/Offscreen.Api`, described in [control-api.md](technical/control-api.md) |
| Database, sources, secrets and discovery | `core/src/Offscreen.Infrastructure` |
| Startup and settings of the core | `core/src/Offscreen.Host`, [`.env.example`](../.env.example) |
| Screens of the TV client | `clients/apps/tv/lib/src` |
| Screens of the mobile app | `clients/apps/mobile/lib/src` |
| Code shared by the clients | `clients/packages` |
| Texts of the interface | `clients/packages/offscreen_l10n/lib/src/arb` |
| Files of the sample library | [`scripts/sample-library.json`](../scripts/sample-library.json) |
| Packages and installers | `scripts/packaging` |
| Architecture and decisions | `docs/src`, see [docs/README.md](README.md) |

The layout planned for the whole project is in [repository-layout.md](technical/repository-layout.md), and the workflow to get a change merged in [CONTRIBUTING.md](../CONTRIBUTING.md).

## Troubleshooting

| Message | Cause and fix |
|---|---|
| `Port 8420 is taken` | A core or an installed Offscreen is running. Close it. |
| `Building with plugins requires symlink support` | Turn on Developer Mode in the Windows settings. |
| Films are missing from the library | The download is still running or a file failed: read `samples/data/download.log`, then run `start` again, which only fetches what is missing. |
| `The core did not start` | The log printed with the message is also in `samples/data/core.log`. |
