import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_api/offscreen_api.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_mobile/main.dart';
import 'package:offscreen_mobile/src/screens/movie_detail_screen.dart';
import 'package:offscreen_mobile/src/widgets/media_card.dart';

import 'fake_api_client.dart';

Widget _detail(OffscreenApiClient apiClient) => MaterialApp(
  localizationsDelegates: OffscreenLocalizations.localizationsDelegates,
  supportedLocales: OffscreenLocalizations.supportedLocales,
  home: MovieDetailScreen(apiClient: apiClient, movieId: 1),
);

void main() {
  testWidgets('tapping a movie in the library opens its detail', (
    tester,
  ) async {
    await tester.pumpWidget(
      OffscreenMobileApp(
        apiClient: fakeApiClient(
          movies: sampleMovies,
          movieDetail: sampleMovieDetail,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Big Buck Bunny'));
    await tester.pumpAndSettle();

    expect(find.byType(MovieDetailScreen), findsOneWidget);
    expect(find.text('2008  ·  10 min'), findsOneWidget);
  });

  testWidgets('tapping a recent movie opens its detail', (tester) async {
    await tester.pumpWidget(
      OffscreenMobileApp(
        apiClient: fakeApiClient(
          recent: sampleRecent,
          movieDetail: sampleMovieDetail,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(MediaCard).first);
    await tester.pumpAndSettle();

    expect(find.byType(MovieDetailScreen), findsOneWidget);
    expect(find.text('2008  ·  10 min'), findsOneWidget);
  });

  testWidgets('play is disabled until playback is available on mobile', (
    tester,
  ) async {
    await tester.pumpWidget(
      _detail(fakeApiClient(movieDetail: sampleMovieDetail)),
    );
    await tester.pumpAndSettle();

    final button = tester.widget<FilledButton>(find.bySubtype<FilledButton>());
    expect(button.onPressed, isNull);
  });

  testWidgets('shows an error when the movie cannot be loaded', (tester) async {
    await tester.pumpWidget(_detail(fakeApiClient()));
    await tester.pumpAndSettle();

    expect(find.text('This movie could not be loaded.'), findsOneWidget);
  });
}
