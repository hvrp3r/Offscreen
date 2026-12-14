# Sample library

> Status: draft.

A library of freely licensed media to exercise the whole chain: add a source, scan it, play. Its file names are chosen to stress [recognition](library.md#recognition).

No media is committed. [`scripts/sample-library.json`](../../scripts/sample-library.json) lists each file with its download address, size, checksum, license and target name, and [`scripts/sample-library.py`](../../scripts/sample-library.py) installs them. The script needs Python 3.9 or later and no other package, so the same command works on Linux and Windows.

## Install

```sh
python3 scripts/sample-library.py
```

On Windows, use `python` instead of `python3`.

This downloads about 820 MB into `samples/media`, which Git ignores. Pass `--dest <folder>` to install elsewhere. Each file gets a `<name>.license.txt` next to it with its title, author, license and source.

Running the command again only downloads the files that are missing or do not match the manifest. A file that fails is reported at the end and the command exits with an error. Wikimedia limits how fast anonymous clients may download: when it refuses a request and names a delay, the script waits that long (up to 15 minutes) before retrying, so a first install can pause.

To use the library, add the folder as a local source. To try the SMB provider, share the same folder with the operating system (Windows file sharing or Samba) and add it as `smb://host/share`.

## Contents

| Folder | Content | Sources |
|---|---|---|
| `Movies` | 11 short films | Blender Studio open movies (CC BY), silent films in the public domain |
| `Series` | 3 episodes of *Caminandes* | Blender Studio (CC BY, CC BY-SA) |
| `Music` | 57 tracks in FLAC, MP3 and Ogg | Kimiko Ishizaka (CC0), Komiku (CC0), Josh Woodward (CC BY) |
| `Podcasts` | 7 episodes of 3 shows | Hacker Public Radio, Free as in Freedom, Podcast Linux (CC BY-SA) |

Only public domain, CC0, CC BY and CC BY-SA works are included: anyone can redistribute them, commercially or not.

The public domain films are old enough to be free in both the United States and the European Union, and the versions chosen have no soundtrack: music added to a silent film can be under copyright even when the film is not.

## Check recognition

```sh
python3 scripts/sample-library.py check
```

This needs the .NET SDK. It builds the core, starts it with an empty database in a temporary folder, scans the library through the control API and lists every file that is not recognized as the manifest expects. Your own library is not touched. The core listens on a free port for the duration of the scan.

Add `--names-only` to run the same check on empty files with the same names, without downloading anything. Recognition only reads paths, so the result is identical.

## Known gaps

The `expected` field of the manifest describes what each path means to a person. The differences below are limits of the current rules. They are kept in the library on purpose.

| Case | Example | Result today |
|---|---|---|
| Underscores before the year | `tears_of_steel_2012_1080p.mp4` | No year, release tags kept in the title |
| Year at the end of the name | `Coffee Run 2020.webm` | No year |
| Year before 1900 | `The Pillar of Fire (1899).webm` | No year |
| Title given by the folder | `Fantasmagorie (1908)/movie.webm` | Titled `movie` |
| `.ogv` video | `Le baquet de Mesmer (1905).ogv` | Not indexed |
| Release tags after an episode | `Caminandes.S01E01.Llama.Drama.1080p.mp4` | Tag kept in the episode title |
| `1x03` numbering | `Caminandes 1x03 Llamigos.webm` | Indexed as a movie |
| Period inside a title | `04 A Thousand Skins Pt. 2.ogg` | Period replaced by a space |
| Underscore after the track number | `01_Tale_on_the_Late_Main_Theme.mp3` | No number, number kept in the title |
| Disc folder and disc-track number | `Tale on the Late/CD2/1-13 The Wind.mp3` | Album `CD2`, wrong artist and number |
| Track at the root of the music folder | `Music/Josh Woodward - Anchor.ogg` | Album `Music` |
| Podcast episode | `Podcasts/Hacker Public Radio/hpr2939.ogg` | Indexed as a music track |

## Change the library

Add an entry to the manifest:

- `url`, `size` and `sha1`: from the host, which publishes them for Internet Archive and Wikimedia Commons files, so an entry can be checked against its source without downloading it. Commit only addresses of files that do not change.
- `path`: where the file is installed, relative to the library.
- `expected`: what recognition should find.
- The enclosing work carries `author`, `license`, `license_url` and `source`, the page that states the license. Read it: the license shown by a mirror can differ from the one the author gives.
