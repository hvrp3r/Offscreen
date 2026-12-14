# Free films

A content source for Blender open movies and public domain films, streamed from the [Internet Archive](https://archive.org).

| Collection | Content | Why it can be shown |
|---|---|---|
| Blender open movies | Seven films picked by hand | Creative Commons Attribution, per film below |
| Public domain classics | Four features picked by hand | Public domain in the United States |
| Silent era | Search of `silent_films` | Published in 1930 or before, and marked as free by its uploader |
| Prelinger Archives | Search of `prelinger` | Marked as free by the archive |

Only public domain, CC0, CC BY and CC BY-SA items are listed. A film found by search is checked again before it is played.

**Public domain is judged under United States law.** Another country may judge differently, in particular for a film made outside the United States or by authors who were not American, such as some silent films. Creative Commons films do not depend on the country.

## Blender films

| Film | License | Stated at |
|---|---|---|
| Elephants Dream | CC BY 2.5 | https://orange.blender.org |
| Big Buck Bunny | CC BY 3.0 | https://peach.blender.org/about/ |
| Sintel | CC BY 3.0 | https://durian.blender.org/sharing/ |
| Tears of Steel | CC BY 3.0 | https://mango.blender.org/sharing/ |
| Cosmos Laundromat: First Cycle | CC BY 3.0 | https://gooseberry.blender.org/about/ |
| Sprite Fright, Wing It! | CC BY 4.0 | https://studio.blender.org/terms-and-conditions/ |

## Classics

| Film | Reason generally given for its public domain status |
|---|---|
| His Girl Friday (1940) | Copyright not renewed |
| House on Haunted Hill (1959) | Copyright not renewed |
| The Little Shop of Horrors (1960) | Copyright not renewed |
| Night of the Living Dead (1968) | Released without a copyright notice |

## Permissions

`network`, limited to `archive.org`: searching and reading the files of an item. The video itself is fetched by the player, not by the extension.

## Build

```sh
scripts/extensions.sh build
```

The package is written to `dist/internet-archive.offx`. Its tests are in `core/tests/Offscreen.Extensions.Tests` and answer in place of the Internet Archive.
