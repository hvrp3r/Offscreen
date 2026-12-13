import 'package:flutter_test/flutter_test.dart';
import 'package:offscreen_mobile/main.dart';

import 'fake_api_client.dart';

void main() {
  testWidgets('shows category tabs on library screen', (tester) async {
    await tester.pumpWidget(
      OffscreenMobileApp(apiClient: fakeApiClient(movies: sampleMovies)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();

    expect(find.text('Movies'), findsWidgets);
    expect(find.text('Series'), findsOneWidget);
    expect(find.text('Music'), findsOneWidget);
  });

  testWidgets('shows movies when present', (tester) async {
    await tester.pumpWidget(
      OffscreenMobileApp(apiClient: fakeApiClient(movies: sampleMovies)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();

    expect(find.text('Big Buck Bunny'), findsOneWidget);
    expect(find.text('Sintel'), findsOneWidget);
  });

  testWidgets('switching to series shows series', (tester) async {
    await tester.pumpWidget(
      OffscreenMobileApp(
        apiClient: fakeApiClient(
          movies: sampleMovies,
          series: sampleSeries,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Series'));
    await tester.pumpAndSettle();

    expect(find.text('Cosmos Laundromat'), findsOneWidget);
  });

  testWidgets('switching to music shows albums', (tester) async {
    await tester.pumpWidget(
      OffscreenMobileApp(
        apiClient: fakeApiClient(
          movies: sampleMovies,
          albums: sampleAlbums,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Library'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();

    expect(find.text('Blender OST'), findsOneWidget);
  });
}
