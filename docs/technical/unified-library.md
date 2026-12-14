# Unified library

> Status: partly built. A film can have several versions and the items of [content sources](control-api.md#content-sources) are films of the library (steps 1 and 2 of the [order of work](#order-of-work)). Identification, merging, catalogues and the filter are designed but not built.

One list of films, fed by the user's files, by content sources and by metadata providers. A filter keeps the films that can be played, and the source is chosen before playing. Series and music will follow the same model, with episodes and tracks in place of films.

## Titles and versions

A **title** is a film as a work, identified by its [provider links](data-model.md#key-fields). A **version** is one way to play it: a file of a storage source, or an item of a content source. Clients call the origin of a version its source.

A title has any number of versions. With none, it comes from a catalogue: it can be browsed but not played.

| Table | Content |
|---|---|
| `movies` | The title. It has no file of its own, which would limit a film to one |
| `movie_versions` | A film, either a media file or a content entry, and when it was last played |
| `content_entries` | What a content source listed: extension id, item id, title, year, duration, license, credit, poster and page addresses, date last seen |
| `movie_links` | A film and its identifier at a metadata provider, unique per provider and identifier. Not built |

Playback progress belongs to the title, not to the file, so that it survives a change of version. Nothing writes it yet.

## Content sources in the library

The core walks the collections of each content source in the background and stores their items as content entries, each one a film with one version. The media address is still resolved when playback starts.

- The walk runs when the core starts, then every day, or 15 minutes after a walk that failed.
- A walk that fails keeps the previous entries. An entry absent from a complete walk is removed 7 days after it was last seen.
- Calls to one extension run one at a time, so the walk asks for one page per call and pauses a second between two, which lets the calls of the user go first.
- Searched collections can hold thousands of items: the core keeps 500 entries per source (`Extensions:EntriesPerSource`). The walk takes one page of each collection in turn, so that the cap does not leave the last collections out.
- `Extensions:Index` set to `false` turns the walk off.

The recently added items of the home screen are those of the user's sources only: a walk adds hundreds of films at once, which would hide them.

## Identifying and merging

A version joins a title by the first rule that applies:

1. The content source gives an identifier a metadata provider knows, in a new optional `externalIds` field of its items.
2. A search by title and year at a metadata provider returns exactly one film with both.
3. Otherwise it stays a title of its own, which the user can attach to another by [correcting the recognition](library.md#recognition).

A title alone never merges two films: a wrong merge plays the wrong one, while a missed merge only shows two entries.

## Catalogues

The `metadata` [contract](extensions.md#types) gains the listing of catalogues and of their pages. A catalogue film enters the database when it gets a version. Until then its page of results is only cached.

## Filter and order

The library is asked for `available` or `all` films.

| Filter | Lists |
|---|---|
| `available`, the default | The titles with at least one version, answered from the database: it works offline and can be sorted freely |
| `all` | The same titles first, then the catalogue of the provider in its own order, without the films already listed |

Sorting both parts together would need the whole catalogue of the provider, so `all` does not. A search shows the matches of the library before those of the provider.

A title whose source is [unreachable](library.md#availability) still counts as available: it stays listed, with playback disabled. Without a metadata provider there is no catalogue, and clients hide the filter.

## Choosing the source

The page of a title lists its versions: the name of the source, then the file name and size of a file, or the license and credit of a content item. One of them has the focus, so a single press still plays: the last one used, else a local file, a network file, then a content source. A version whose content source is stopped or not loaded is shown disabled. The availability of the sources of files is not tracked yet, so their versions are always offered.

Once progress is saved, the resume position will apply to another version only when both last about as long. Otherwise they may be different cuts, and the client will offer to start over.

## TMDB

TMDB is the first catalogue and identification provider. It needs what is not built yet: [extension settings](extensions.md#ui-contributions), for the API key the user enters, kept in the secret store.

Its [terms of use](https://www.themoviedb.org/api-terms-of-use) shape the design:

- Data from TMDB is kept for six months at most, so cached details and artwork are refreshed or dropped before that. Offline use is bounded by it.
- The about screen shows the TMDB logo and the notice "This product uses TMDB and the TMDB APIs but is not endorsed, certified, or otherwise approved by TMDB."

The host follows the `429` answers of the API, whose [limit](https://developer.themoviedb.org/docs/rate-limiting) is not fixed.

## Order of work

Until step 3 nothing identifies a film, so one present in two places is listed twice.

1. Several versions per title, progress per title, and the choice of the source. Built.
2. Content sources in the library, in place of a screen of their own. Built.
3. Extension settings, the TMDB provider, identification and merging.
4. Catalogues and the filter.
