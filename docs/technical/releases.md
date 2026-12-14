# Releases

> Status: draft.

Packages are published on [GitHub releases](https://github.com/hvrp3r/Offscreen/releases), on two channels.

| Channel | Published on | GitHub release | Version |
|---|---|---|---|
| Development | each push to `main` | a single pre-release, tagged `continuous`, replaced every time | `0.1.0-ci.57` |
| Versioned | each `v*` tag | one per tag, a pre-release if the version has a suffix | `0.2.0`, `0.2.0-rc.1` |

The development channel keeps one rolling pre-release rather than one release per push: the download page stays at the same address, version tags keep their meaning, and the release list is not filled with intermediate builds. The price is that earlier development builds are not kept on that page. Their packages remain as artifacts of the workflow run, for as long as GitHub retains them.

## Pipeline

The [release workflow](../../.github/workflows/release.yml) runs on pushes to `main` and on `v*` tags. It calls the [CI workflow](../../.github/workflows/ci.yml), which checks the code and builds the packages, then publishes them only if every job succeeded. A commit of `main` is therefore built once.

Pull requests run the CI workflow alone: their packages are kept as workflow artifacts and nothing is published. Only the publishing job may write to the repository.

Replacing the development build deletes the previous release before creating the new one, so the page is missing while the files upload. If the publication fails, re-run the failed job. Re-running an older workflow does not replace a newer build.

## Version numbers

A versioned release takes its number from the tag. A development build takes `Version` from [`core/Directory.Build.props`](../../core/Directory.Build.props), followed by `-ci.` and the number of commits in the history.

| Package | Version used |
|---|---|
| Core archives, Windows installer | the full version |
| `.deb` | `-` becomes `~`, so `0.1.0~ci.57` is older than `0.1.0` |
| Android | the version name is `MAJOR.MINOR.PATCH`, the version code is the number of commits |

After a release, raise `Version`. Otherwise the following development builds are older than the release for `dpkg`.

## Android signing

The APK of both channels is signed with the key held in these repository secrets. Without them it is signed with a temporary debug key, different for each build, and Android refuses to install it over another one. Pull requests never use the key.

| Secret | Content |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | The keystore file, base64-encoded |
| `ANDROID_KEYSTORE_PASSWORD` | Password of the keystore and of the key |
| `ANDROID_KEY_ALIAS` | Name of the key in the keystore |
