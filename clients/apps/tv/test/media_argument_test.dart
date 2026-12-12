import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_tv/src/media_argument.dart';

void main() {
  test('returns null without a media argument', () {
    expect(mediaFromArguments([]), isNull);
    expect(mediaFromArguments(['--windowed']), isNull);
  });

  test('keeps URLs as they are', () {
    expect(
      mediaFromArguments(['--windowed', 'https://example.org/movie.mkv']),
      Uri.parse('https://example.org/movie.mkv'),
    );
  });

  test('turns paths into absolute file URIs', () {
    final media = mediaFromArguments(['movie.mkv'])!;

    expect(media.scheme, 'file');
    expect(media.toFilePath(), File('movie.mkv').absolute.path);
  });

  test('does not mistake a Windows drive letter for a scheme', () {
    final media = mediaFromArguments([r'C:\Videos\movie.mkv'])!;

    expect(media.scheme, 'file');
  });
}
