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
    this.filePath,
  });

  factory MovieDetail.fromJson(Map<String, dynamic> json) => MovieDetail(
        id: json['id'] as int,
        title: json['title'] as String,
        year: json['year'] as int?,
        runtimeMinutes: json['runtimeMinutes'] as int?,
        posterPath: json['posterPath'] as String?,
        filePath: json['filePath'] as String?,
      );

  final int id;
  final String title;
  final int? year;
  final int? runtimeMinutes;
  final String? posterPath;
  final String? filePath;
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
