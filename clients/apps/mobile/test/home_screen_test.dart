import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_mobile/main.dart';

import 'fake_api_client.dart';

void main() {
  testWidgets('shows empty state when no recent items', (tester) async {
    await tester.pumpWidget(OffscreenMobileApp(apiClient: fakeApiClient()));
    await tester.pumpAndSettle();

    expect(find.text('Add a source to get started.'), findsOneWidget);
  });

  testWidgets('shows hero banner with first recent item', (tester) async {
    await tester.pumpWidget(
      OffscreenMobileApp(apiClient: fakeApiClient(recent: sampleRecent)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Big Buck Bunny'), findsWidgets);
  });

  testWidgets('shows recently added section', (tester) async {
    await tester.pumpWidget(
      OffscreenMobileApp(apiClient: fakeApiClient(recent: sampleRecent)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Recently Added'), findsOneWidget);
  });
}
