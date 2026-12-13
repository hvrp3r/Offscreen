import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class OffscreenApiClient {
  OffscreenApiClient({required this.baseUrl, http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  final String baseUrl;
  final http.Client _http;

  Future<List<MovieSummary>> getMovies() async {
    return _fetchList('$baseUrl/api/v1/library/movies', MovieSummary.fromJson);
  }

  Future<MovieDetail?> getMovie(int id) async {
    try {
      final response =
          await _http.get(Uri.parse('$baseUrl/api/v1/library/movies/$id'));
      if (response.statusCode != 200) return null;
      return MovieDetail.fromJson(
          jsonDecode(response.body) as Map<String, dynamic>);
    } on Exception {
      return null;
    }
  }

  Uri streamUrl(int fileId) => Uri.parse('$baseUrl/api/v1/stream/$fileId');

  Future<List<SeriesSummary>> getSeries() async {
    return _fetchList(
        '$baseUrl/api/v1/library/series', SeriesSummary.fromJson);
  }

  Future<List<AlbumSummary>> getAlbums() async {
    return _fetchList('$baseUrl/api/v1/library/albums', AlbumSummary.fromJson);
  }

  Future<List<RecentItem>> getRecentlyAdded({int limit = 20}) async {
    return _fetchList(
        '$baseUrl/api/v1/library/recent?limit=$limit', RecentItem.fromJson);
  }

  Future<List<T>> _fetchList<T>(
      String url, T Function(Map<String, dynamic>) fromJson) async {
    try {
      final response = await _http.get(Uri.parse(url));
      if (response.statusCode != 200) return [];
      final list = jsonDecode(response.body) as List<dynamic>;
      return list.map((e) => fromJson(e as Map<String, dynamic>)).toList();
    } on Exception {
      return [];
    }
  }
}
