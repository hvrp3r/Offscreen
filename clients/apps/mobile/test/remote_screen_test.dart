import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_mobile/main.dart';

import 'fake_api_client.dart';

void main() {
  testWidgets('remote screen shows not connected in English', (tester) async {
    await tester.pumpWidget(OffscreenMobileApp(apiClient: fakeApiClient()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Remote'));
    await tester.pumpAndSettle();

    expect(find.text('Not connected to a player.'), findsOneWidget);
  });

  testWidgets('remote screen shows not connected in French', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('fr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);

    await tester.pumpWidget(OffscreenMobileApp(apiClient: fakeApiClient()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Télécommande'));
    await tester.pumpAndSettle();

    expect(find.text('Aucun lecteur connecté.'), findsOneWidget);
  });
}
