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
    this.posterUrl,
    this.license,
  });

  factory MovieSummary.fromJson(Map<String, dynamic> json) => MovieSummary(
    id: json['id'] as int,
    title: json['title'] as String,
    year: json['year'] as int?,
    posterPath: json['posterPath'] as String?,
    runtimeMinutes: json['runtimeMinutes'] as int?,
    posterUrl: _webAddress(json['posterUrl']),
    license: json['license'] as String?,
  );

  final int id;
  final String title;
  final int? year;
  final String? posterPath;
  final int? runtimeMinutes;
  final Uri? posterUrl;

  /// The license of a film that only content sources offer.
  final String? license;
}

class MovieDetail {
  const MovieDetail({
    required this.id,
    required this.title,
    this.year,
    this.runtimeMinutes,
    this.posterPath,
    this.posterUrl,
    this.versions = const [],
    this.preferredVersionId,
  });

  factory MovieDetail.fromJson(Map<String, dynamic> json) => MovieDetail(
    id: json['id'] as int,
    title: json['title'] as String,
    year: json['year'] as int?,
    runtimeMinutes: json['runtimeMinutes'] as int?,
    posterPath: json['posterPath'] as String?,
    posterUrl: _webAddress(json['posterUrl']),
    versions: (json['versions'] as List<dynamic>)
        .map((e) => MovieVersion.fromJson(e as Map<String, dynamic>))
        .toList(),
    preferredVersionId: json['preferredVersionId'] as int?,
  );

  final int id;
  final String title;
  final int? year;
  final int? runtimeMinutes;
  final String? posterPath;
  final Uri? posterUrl;

  /// The ways to play the film.
  final List<MovieVersion> versions;

  /// The version to play on a single press, null when none can be played.
  final int? preferredVersionId;
}

/// A file of a source, or an item of a content source.
class MovieVersion {
  const MovieVersion({
    required this.id,
    required this.source,
    this.available = true,
    this.file,
    this.content,
  });

  factory MovieVersion.fromJson(Map<String, dynamic> json) {
    final file = json['file'] as Map<String, dynamic>?;
    final content = json['content'] as Map<String, dynamic>?;
    return MovieVersion(
      id: json['id'] as int,
      source: json['source'] as String,
      available: json['available'] as bool,
      file: file == null ? null : VersionFile.fromJson(file),
      content: content == null ? null : VersionContent.fromJson(content),
    );
  }

  final int id;

  /// The name of where the version comes from.
  final String source;

  final bool available;
  final VersionFile? file;
  final VersionContent? content;
}

class VersionFile {
  const VersionFile({required this.id, required this.name, this.size});

  factory VersionFile.fromJson(Map<String, dynamic> json) => VersionFile(
    id: json['id'] as int,
    name: json['name'] as String,
    size: json['size'] as int?,
  );

  final int id;
  final String name;

  /// In bytes.
  final int? size;
}

class VersionContent {
  const VersionContent({
    required this.sourceId,
    required this.itemId,
    required this.licenseName,
    this.credit,
  });

  factory VersionContent.fromJson(Map<String, dynamic> json) => VersionContent(
    sourceId: json['sourceId'] as String,
    itemId: json['itemId'] as String,
    licenseName: json['licenseName'] as String,
    credit: json['credit'] as String?,
  );

  final String sourceId;
  final String itemId;
  final String licenseName;

  /// Who to attribute the work to.
  final String? credit;
}

Uri? _webAddress(Object? value) {
  final url = value is String ? Uri.tryParse(value) : null;
  return url != null && url.scheme == 'https' ? url : null;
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

enum ContentFailure {
  /// The source could not answer, and can be asked again.
  unavailable,

  /// The source crashed, and stays so until the core restarts.
  stopped,

  coreUnreachable,
  unknown,
}

class ContentException implements Exception {
  const ContentException(this.failure);

  final ContentFailure failure;

  @override
  String toString() => 'ContentException(${failure.name})';
}
