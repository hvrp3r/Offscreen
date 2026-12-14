class ServerHealth {
  const ServerHealth({
    required this.version,
    required this.local,
    required this.authorized,
    this.name = '',
  });

  factory ServerHealth.fromJson(Map<String, dynamic> json) {
    final local = json['local'] as bool? ?? true;
    return ServerHealth(
      version: json['version'] as String? ?? '',
      local: local,
      authorized: json['authorized'] as bool? ?? local,
      name: json['name'] as String? ?? '',
    );
  }

  final String version;

  /// Whether the core sees this client as running on its own machine.
  final bool local;

  /// Whether the core lets this client in: it is local or paired.
  final bool authorized;

  final String name;
}

class MovieSummary {
  const MovieSummary({
    required this.id,
    required this.title,
    this.year,
    this.posterPath,
    this.runtimeMinutes,
  });

  factory MovieSummary.fromJson(Map<String, dynamic> json) => MovieSummary(
    id: json['id'] as int,
    title: json['title'] as String,
    year: json['year'] as int?,
    posterPath: json['posterPath'] as String?,
    runtimeMinutes: json['runtimeMinutes'] as int?,
  );

  final int id;
  final String title;
  final int? year;
  final String? posterPath;
  final int? runtimeMinutes;
}

class MovieDetail {
  const MovieDetail({
    required this.id,
    required this.title,
    this.year,
    this.runtimeMinutes,
    this.posterPath,
    this.fileId,
  });

  factory MovieDetail.fromJson(Map<String, dynamic> json) => MovieDetail(
    id: json['id'] as int,
    title: json['title'] as String,
    year: json['year'] as int?,
    runtimeMinutes: json['runtimeMinutes'] as int?,
    posterPath: json['posterPath'] as String?,
    fileId: json['fileId'] as int?,
  );

  final int id;
  final String title;
  final int? year;
  final int? runtimeMinutes;
  final String? posterPath;
  final int? fileId;
}

class SeriesSummary {
  const SeriesSummary({
    required this.id,
    required this.title,
    this.year,
    this.posterPath,
  });

  factory SeriesSummary.fromJson(Map<String, dynamic> json) => SeriesSummary(
    id: json['id'] as int,
    title: json['title'] as String,
    year: json['year'] as int?,
    posterPath: json['posterPath'] as String?,
  );

  final int id;
  final String title;
  final int? year;
  final String? posterPath;
}

class AlbumSummary {
  const AlbumSummary({
    required this.id,
    required this.title,
    this.year,
    this.coverPath,
  });

  factory AlbumSummary.fromJson(Map<String, dynamic> json) => AlbumSummary(
    id: json['id'] as int,
    title: json['title'] as String,
    year: json['year'] as int?,
    coverPath: json['coverPath'] as String?,
  );

  final int id;
  final String title;
  final int? year;
  final String? coverPath;
}

class RecentItem {
  const RecentItem({
    required this.kind,
    required this.id,
    required this.title,
    this.year,
    required this.addedAt,
  });

  factory RecentItem.fromJson(Map<String, dynamic> json) => RecentItem(
    kind: json['kind'] as String,
    id: json['id'] as int,
    title: json['title'] as String,
    year: json['year'] as int?,
    addedAt: DateTime.parse(json['addedAt'] as String),
  );

  final String kind;
  final int id;
  final String title;
  final int? year;
  final DateTime addedAt;
}

class MediaSource {
  const MediaSource({
    required this.id,
    required this.name,
    required this.kind,
    required this.uri,
  });

  factory MediaSource.fromJson(Map<String, dynamic> json) => MediaSource(
    id: json['id'] as int,
    name: json['name'] as String,
    kind: json['kind'] as String,
    uri: json['uri'] as String,
  );

  final int id;
  final String name;
  final String kind;
  final String uri;
}

class SourceCredentials {
  const SourceCredentials({
    required this.username,
    required this.password,
    this.domain = '',
  });

  final String username;
  final String password;
  final String domain;

  Map<String, dynamic> toJson() => {
    'username': username,
    'password': password,
    'domain': domain,
  };
}

class ShareList {
  const ShareList({required this.address, required this.shares});

  factory ShareList.fromJson(Map<String, dynamic> json) => ShareList(
    address: json['address'] as String,
    shares: (json['shares'] as List<dynamic>).cast<String>(),
  );

  final String address;
  final List<String> shares;
}

class ScanSummary {
  const ScanSummary({
    required this.added,
    required this.removed,
    required this.moved,
    required this.modified,
  });

  factory ScanSummary.fromJson(Map<String, dynamic> json) => ScanSummary(
    added: json['added'] as int,
    removed: json['removed'] as int,
    moved: json['moved'] as int,
    modified: json['modified'] as int,
  );

  final int added;
  final int removed;
  final int moved;
  final int modified;
}

enum SourceFailure {
  invalidAddress,
  unreachable,
  accessDenied,
  notFound,
  duplicate,
  coreUnreachable,
  unknown,
}

/// The library could not be fetched from the core.
class CoreUnavailableException implements Exception {
  const CoreUnavailableException();
}

class SourceException implements Exception {
  const SourceException(this.failure);

  final SourceFailure failure;

  @override
  String toString() => 'SourceException(${failure.name})';
}
