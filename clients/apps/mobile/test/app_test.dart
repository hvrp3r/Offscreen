import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_mobile/main.dart';

import 'fake_api_client.dart';

void main() {
  testWidgets('bottom navigation shows four destinations', (tester) async {
    await tester.pumpWidget(OffscreenMobileApp(apiClient: fakeApiClient()));
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Library'), findsOneWidget);
    expect(find.text('Remote'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('tapping Library switches to library screen', (tester) async {
    await tester.pumpWidget(OffscreenMobileApp(
      apiClient: fakeApiClient(movies: sampleMovies),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();

    expect(find.text('Movies'), findsOneWidget);
    expect(find.text('Series'), findsOneWidget);
    expect(find.text('Music'), findsOneWidget);
  });

  testWidgets('tapping Remote shows not connected message', (tester) async {
    await tester.pumpWidget(OffscreenMobileApp(apiClient: fakeApiClient()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Remote'));
    await tester.pumpAndSettle();

    expect(find.text('Not connected to a player.'), findsOneWidget);
  });

  testWidgets('French locale shows translated nav labels', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(OffscreenMobileApp(apiClient: fakeApiClient()));
    await tester.pumpAndSettle();

    expect(find.text('Accueil'), findsOneWidget);
    expect(find.text('Bibliothèque'), findsOneWidget);
    expect(find.text('Télécommande'), findsOneWidget);
    expect(find.text('Paramètres'), findsOneWidget);
  });
}
