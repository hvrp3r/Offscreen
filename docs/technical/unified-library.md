# Unified library

> Status: designed, not built. Today the library lists scanned files, one per film, and [content sources](control-api.md#content-sources) are browsed on their own screen.

One list of films, fed by the user's files, by content sources and by metadata providers. A filter keeps the films that can be played, and the source is chosen before playing. Series and music will follow the same model, with episodes and tracks in place of films.

## Titles and versions

A **title** is a film as a work, identified by its [provider links](data-model.md#key-fields). A **version** is one way to play it: a file of a storage source, or an item of a content source. Clients call the origin of a version its source.

A title has any number of versions. With none, it comes from a catalogue: it can be browsed but not played.

| Table | Content |
|---|---|
| `movies` | The title. `file_id` goes away, since it limits a film to one file |
| `movie_versions` | A film and either a media file or a content entry |
| `content_entries` | What a content source listed: extension id, item id, title, year, duration, license, poster and page addresses, date last seen |
| `movie_links` | A film and its identifier at a metadata provider, unique per provider and identifier |

Playback progress moves from the file to the title, so that it survives a change of version. Nothing writes it yet, so there is nothing to convert.

## Content sources in the library

The core walks the collections of each content source in the background and stores their items as content entries. The media address is still resolved when playback starts.

- A walk that fails keeps the previous entries. An entry absent from a complete walk is removed after the same grace period as a missing file.
- Calls to one extension run one at a time, so the walk asks for one page per call and lets the calls of the user go first.
- Searched collections can hold thousands of items: the core caps the entries kept per source.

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

The page of a title lists its versions: the name of the source, the file name and size of a file, the license of a content item. One of them has the focus, so a single press still plays: the last one used, else a local file, a network file, then a content source. A version whose source is unreachable or stopped is shown disabled.

The resume position applies to another version only when both last about as long. Otherwise they may be different cuts, and the client offers to start over.

## TMDB

TMDB is the first catalogue and identification provider. It needs what is not built yet: [extension settings](extensions.md#ui-contributions), for the API key the user enters, kept in the secret store.

Its [terms of use](https://www.themoviedb.org/api-terms-of-use) shape the design:

- Data from TMDB is kept for six months at most, so cached details and artwork are refreshed or dropped before that. Offline use is bounded by it.
- The about screen shows the TMDB logo and the notice "This product uses TMDB and the TMDB APIs but is not endorsed, certified, or otherwise approved by TMDB."

The host follows the `429` answers of the API, whose [limit](https://developer.themoviedb.org/docs/rate-limiting) is not fixed.

## Order of work

Until step 3 nothing identifies a film, so one present in two places is listed twice.

1. Several versions per title, progress per title, and the choice of the source.
2. Content sources in the library. The free films screen and its rail entry are removed.
3. Extension settings, the TMDB provider, identification and merging.
4. Catalogues and the filter.
