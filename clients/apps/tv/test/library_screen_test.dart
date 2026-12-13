import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_l10n/offscreen_l10n.dart';
import 'package:offscreen_ui/offscreen_ui.dart';
import 'package:offscreen_tv/main.dart';

import 'fake_api_client.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: offscreenDarkTheme(),
      localizationsDelegates: OffscreenLocalizations.localizationsDelegates,
      supportedLocales: OffscreenLocalizations.supportedLocales,
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('shows category tabs', (tester) async {
    await tester.pumpWidget(_wrap(LibraryScreen(apiClient: fakeApiClient())));
    await tester.pumpAndSettle();

    expect(find.text('Movies'), findsOneWidget);
    expect(find.text('Series'), findsOneWidget);
    expect(find.text('Music'), findsOneWidget);
  });

  testWidgets('shows empty state for movies', (tester) async {
    await tester.pumpWidget(_wrap(LibraryScreen(apiClient: fakeApiClient())));
    await tester.pumpAndSettle();

    expect(find.text('No Movies in your library yet.'), findsOneWidget);
  });

  testWidgets('shows movies when present', (tester) async {
    await tester.pumpWidget(_wrap(LibraryScreen(
      apiClient: fakeApiClient(movies: sampleMovies),
    )));
    await tester.pumpAndSettle();

    expect(find.text('Big Buck Bunny'), findsOneWidget);
    expect(find.text('Sintel'), findsOneWidget);
  });

  testWidgets('switching to series category shows series', (tester) async {
    await tester.pumpWidget(_wrap(LibraryScreen(
      apiClient: fakeApiClient(series: sampleSeries),
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Series'));
    await tester.pumpAndSettle();

    expect(find.text('Cosmos Laundromat'), findsOneWidget);
  });

  testWidgets('switching to music category shows albums', (tester) async {
    await tester.pumpWidget(_wrap(LibraryScreen(
      apiClient: fakeApiClient(albums: sampleAlbums),
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();

    expect(find.text('Blender OST'), findsOneWidget);
  });

  testWidgets('category tabs show in French', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(_wrap(LibraryScreen(apiClient: fakeApiClient())));
    await tester.pumpAndSettle();

    expect(find.text('Films'), findsOneWidget);
    expect(find.text('Séries'), findsOneWidget);
    expect(find.text('Musique'), findsOneWidget);
  });

  testWidgets('enter key switches category', (tester) async {
    await tester.pumpWidget(_wrap(LibraryScreen(
      apiClient: fakeApiClient(series: sampleSeries),
    )));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('Cosmos Laundromat'), findsOneWidget);
  });
}
