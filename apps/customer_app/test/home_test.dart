import 'package:customer_app/app/app.dart';
import 'package:customer_app/core/api/api_client.dart';
import 'package:customer_app/core/providers.dart';
import 'package:customer_app/features/onboarding/onboarding_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

Map<String, dynamic> _product(String id, {bool featured = false}) => {
  'id': id,
  'name': 'Trail $id',
  'brand': 'Hero',
  'product_type': 'new_cycle',
  'condition': 'new',
  'price': 24999,
  'is_available': true,
  'in_stock': true,
  'stock_quantity': 5,
  'is_featured': featured,
};

Future<void> _pumpHome(
  WidgetTester tester, {
  List<Map<String, dynamic>> banners = const [],
}) async {
  tester.view.physicalSize = const Size(393 * 3, 852 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final auth = FakeAuthService();
  final http = StubAdapter(
    (o) => switch (o.path) {
      '/auth/me' => jsonBody(meJson()),
      '/cart' => jsonBody({'id': 'c', 'items': [], 'summary': {}}),
      '/banners' => jsonBody(banners),
      '/categories' when o.queryParameters['parent_id'] != null => jsonBody([
        {'id': 's1', 'kind': 'spare_part', 'name': 'Brakes', 'slug': 'brakes'},
        {
          'id': 's2',
          'kind': 'spare_part',
          'name': 'Gears & Drivetrain',
          'slug': 'gears',
        },
        {'id': 's3', 'kind': 'spare_part', 'name': 'Tyres', 'slug': 'tyres'},
      ]),
      '/categories' => jsonBody([
        {'id': 'c1', 'kind': 'new_cycle', 'name': 'Cycles', 'slug': 'cycles'},
        {'id': 'c2', 'kind': 'spare_part', 'name': 'Parts', 'slug': 'parts'},
        {
          'id': 'c3',
          'kind': 'accessory',
          'name': 'Accessories',
          'slug': 'accessories',
        },
      ]),
      '/products' => jsonBody({
        'items': [_product('p1', featured: true), _product('p2')],
        'total': 2,
        'page': 1,
        'limit': 10,
        'pages': 1,
      }),
      _ => jsonBody({
        'items': [],
        'total': 0,
        'page': 1,
        'limit': 20,
        'pages': 0,
      }),
    },
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        onboardingStoreProvider.overrideWithValue(FakeOnboardingStore()),
        authServiceProvider.overrideWithValue(auth),
        apiClientProvider.overrideWith(
          (ref) => ApiClient(
            baseUrl: 'http://x/api/v1',
            readToken: auth.accessToken,
            dio: Dio()..httpClientAdapter = http,
          ),
        ),
      ],
      child: const CustomerApp(),
    ),
  );
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

void main() {
  setUp(() => TestWidgetsFlutterBinding.ensureInitialized());

  testWidgets('home shows the reference sections from backend data', (
    tester,
  ) async {
    await _pumpHome(tester);
    expect(find.textContaining('Hello, Asha'), findsOneWidget);
    expect(find.text('Search cycles, parts, accessories...'), findsOneWidget);
    expect(find.text('Shop by Category'), findsOneWidget);
    for (final c in ['Cycles', 'Parts', 'Accessories']) {
      expect(find.text(c), findsWidgets);
    }
    expect(find.text('Cycle Servicing & Repair'), findsOneWidget);
    // the servicing card is bundled artwork now: its text lives in the image, so check the image is there
    expect(
      find.bySemanticsLabel(RegExp('Doorstep pickup and drop-off')),
      findsOneWidget,
    );
    // bottom navigation
    for (final l in ['Home', 'Categories', 'Services', 'Wishlist', 'Profile']) {
      expect(find.text(l), findsWidgets);
    }
    // no invented promotions
    expect(find.textContaining('Today'), findsNothing);
  });

  testWidgets('trending row shows backend products with a Featured badge', (
    tester,
  ) async {
    await _pumpHome(tester);
    await tester.scrollUntilVisible(
      find.text('Trending Cycles'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Trending Cycles'), findsOneWidget);
    expect(find.text('Trail p1'), findsWidgets);
    expect(find.text('Featured'), findsOneWidget); // only the featured product
  });

  testWidgets(
    'home has one main banner under the search bar, with no carousel',
    (tester) async {
      await _pumpHome(tester);
      String? assetOf(Image i) =>
          i.image is AssetImage ? (i.image as AssetImage).assetName : null;
      final banners = tester
          .widgetList<Image>(find.byType(Image))
          .map(assetOf)
          .where((a) => a != null && a.contains('home_banner_main'))
          .toList();
      expect(banners, ['assets/images/home/home_banner_main.jpg']);
      expect(find.byType(PageView), findsNothing);
    },
  );

  testWidgets('category tiles use the bundled icon artwork', (tester) async {
    await _pumpHome(tester);
    String? assetOf(Image i) =>
        i.image is AssetImage ? (i.image as AssetImage).assetName : null;
    final assets = tester
        .widgetList<Image>(find.byType(Image))
        .map(assetOf)
        .whereType<String>()
        .toList();
    expect(
      assets,
      containsAll([
        'assets/images/categories/cycles.png',
        'assets/images/categories/parts.png',
        'assets/images/categories/accessories.png',
      ]),
    );
  });

  testWidgets('opening Parts shows the sub-category photo tiles', (
    tester,
  ) async {
    await _pumpHome(tester);
    await tester.tap(find.text('Parts'));
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(find.text('Brakes'), findsOneWidget);
    expect(find.text('Gears & Drivetrain'), findsOneWidget);
    final assets = tester
        .widgetList<Image>(find.byType(Image))
        .map(
          (i) => i.image is AssetImage ? (i.image as AssetImage).assetName : '',
        )
        .toList();
    expect(
      assets,
      containsAll([
        'assets/images/parts/brakes.jpg',
        'assets/images/parts/gears_drivetrain.jpg',
        'assets/images/parts/tyres.jpg',
      ]),
    );
  });
}
