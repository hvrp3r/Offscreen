class SeriesDetail {
  const SeriesDetail({
    required this.id,
    required this.title,
    this.year,
    this.overview,
    this.seasons = const [],
  });

  factory SeriesDetail.fromJson(Map<String, dynamic> json) => SeriesDetail(
    id: json['id'] as int,
    title: json['title'] as String,
    year: json['year'] as int?,
    overview: json['overview'] as String?,
    seasons: _list(json['seasons'], Season.fromJson),
  );

  final int id;
  final String title;
  final int? year;
  final String? overview;

  /// In watching order, the specials last.
  final List<Season> seasons;
}

class Season {
  const Season({required this.number, this.title, this.episodes = const []});

  factory Season.fromJson(Map<String, dynamic> json) => Season(
    number: json['number'] as int,
    title: json['title'] as String?,
    episodes: _list(json['episodes'], Episode.fromJson),
  );

  /// 0 for the specials.
  final int number;
  final String? title;
  final List<Episode> episodes;
}

class Episode {
  const Episode({
    required this.id,
    required this.number,
    required this.fileId,
    this.title,
    this.runtimeMinutes,
  });

  factory Episode.fromJson(Map<String, dynamic> json) => Episode(
    id: json['id'] as int,
    number: json['number'] as int,
    fileId: json['fileId'] as int,
    title: json['title'] as String?,
    runtimeMinutes: json['runtimeMinutes'] as int?,
  );

  final int id;
  final int number;
  final int fileId;
  final String? title;
  final int? runtimeMinutes;
}

class Track {
  const Track({
    required this.id,
    required this.title,
    required this.fileId,
    this.discNumber = 1,
    this.trackNumber,
    this.durationMs,
    this.artist,
    this.album,
  });

  factory Track.fromJson(Map<String, dynamic> json) => Track(
    id: json['id'] as int,
    title: json['title'] as String,
    fileId: json['fileId'] as int,
    discNumber: json['discNumber'] as int,
    trackNumber: json['trackNumber'] as int?,
    durationMs: json['durationMs'] as int?,
    artist: json['artist'] as String?,
    album: json['album'] as String?,
  );

  final int id;
  final String title;
  final int fileId;
  final int discNumber;
  final int? trackNumber;
  final int? durationMs;
  final String? artist;
  final String? album;
}

class AlbumDetail {
  const AlbumDetail({
    required this.id,
    required this.title,
    this.year,
    this.artist,
    this.tracks = const [],
  });

  factory AlbumDetail.fromJson(Map<String, dynamic> json) => AlbumDetail(
    id: json['id'] as int,
    title: json['title'] as String,
    year: json['year'] as int?,
    artist: json['artist'] as String?,
    tracks: _list(json['tracks'], Track.fromJson),
  );

  final int id;
  final String title;
  final int? year;
  final String? artist;
  final List<Track> tracks;
}

class ArtistSummary {
  const ArtistSummary({required this.id, required this.name});

  factory ArtistSummary.fromJson(Map<String, dynamic> json) =>
      ArtistSummary(id: json['id'] as int, name: json['name'] as String);

  final int id;
  final String name;
}

class ArtistDetail {
  const ArtistDetail({
    required this.id,
    required this.name,
    this.albums = const [],
    this.tracks = const [],
  });

  factory ArtistDetail.fromJson(Map<String, dynamic> json) => ArtistDetail(
    id: json['id'] as int,
    name: json['name'] as String,
    albums: _list(json['albums'], ArtistAlbum.fromJson),
    tracks: _list(json['tracks'], Track.fromJson),
  );

  final int id;
  final String name;
  final List<ArtistAlbum> albums;

  /// Album by album, then the tracks of no album.
  final List<Track> tracks;
}

class ArtistAlbum {
  const ArtistAlbum({required this.id, required this.title, this.year});

  factory ArtistAlbum.fromJson(Map<String, dynamic> json) => ArtistAlbum(
    id: json['id'] as int,
    title: json['title'] as String,
    year: json['year'] as int?,
  );

  final int id;
  final String title;
  final int? year;
}

List<T> _list<T>(Object? json, T Function(Map<String, dynamic>) fromJson) =>
    (json as List<dynamic>)
        .map((e) => fromJson(e as Map<String, dynamic>))
        .toList();
