import 'package:flutter/material.dart';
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
  testWidgets('shows empty state when library has no items', (tester) async {
    await tester.pumpWidget(_wrap(HomeScreen(apiClient: fakeApiClient())));
    await tester.pumpAndSettle();

    expect(find.text('Add a source to get started.'), findsOneWidget);
  });

  testWidgets('shows hero banner with first item', (tester) async {
    await tester.pumpWidget(_wrap(HomeScreen(
      apiClient: fakeApiClient(recent: sampleRecent),
    )));
    await tester.pumpAndSettle();

    expect(find.text('Big Buck Bunny'), findsWidgets);
  });

  testWidgets('shows recently added section', (tester) async {
    await tester.pumpWidget(_wrap(HomeScreen(
      apiClient: fakeApiClient(recent: sampleRecent),
    )));
    await tester.pumpAndSettle();

    expect(find.text('Recently Added'), findsOneWidget);
    expect(find.text('Cosmos Laundromat'), findsOneWidget);
    expect(find.text('Blender OST'), findsOneWidget);
  });

  testWidgets('shows year as subtitle on cards', (tester) async {
    await tester.pumpWidget(_wrap(HomeScreen(
      apiClient: fakeApiClient(recent: sampleRecent),
    )));
    await tester.pumpAndSettle();

    expect(find.text('2008'), findsWidgets);
  });

  testWidgets('empty state shows in French', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(_wrap(HomeScreen(apiClient: fakeApiClient())));
    await tester.pumpAndSettle();

    expect(find.text('Ajoutez une source pour commencer.'), findsOneWidget);
  });
}
