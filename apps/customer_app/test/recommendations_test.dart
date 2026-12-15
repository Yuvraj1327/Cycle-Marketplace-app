import 'package:customer_app/app/theme.dart';
import 'package:customer_app/core/api/api_client.dart';
import 'package:customer_app/core/providers.dart';
import 'package:customer_app/features/products/models.dart';
import 'package:customer_app/features/products/recommendations.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/fakes.dart';

Map<String, dynamic> _p(String id, String name) => {
  'id': id,
  'name': name,
  'brand': 'Hero',
  'product_type': 'new_cycle',
  'category_id': 'cat-1',
  'condition': 'new',
  'price': 24999,
  'is_available': true,
  'in_stock': true,
  'stock_quantity': 5,
  'is_featured': false,
};

Map<String, dynamic> _recs({
  List<Map<String, dynamic>> related = const [],
  List<Map<String, dynamic>> more = const [],
  List<Map<String, dynamic>> similar = const [],
}) => {
  'category': {'id': 'cat-1', 'name': 'Mountain'},
  'root_category': {'id': 'root-1', 'name': 'New Cycles'},
  'product_type': 'new_cycle',
  'related': related,
  'more_from_category': more,
  'similar': similar,
};

Future<StubAdapter> _pump(
  WidgetTester tester,
  ResponseBody Function(RequestOptions) recs, {
  List<String>? opened,
}) async {
  tester.view.physicalSize = const Size(393 * 3, 852 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final http = StubAdapter(recs);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(
          body: SingleChildScrollView(
            child: ProductRecommendationsSection(productId: 'cur'),
          ),
        ),
      ),
      GoRoute(
        path: '/products',
        builder: (_, s) {
          opened?.add(s.uri.toString());
          return const Scaffold(body: Text('product list'));
        },
      ),
      GoRoute(
        path: '/product/:id',
        builder: (_, s) {
          opened?.add('/product/${s.pathParameters['id']}');
          return const Scaffold(body: Text('product detail'));
        },
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWith(
          (ref) => ApiClient(
            baseUrl: 'http://x/api/v1',
            readToken: () async => null,
            dio: Dio()..httpClientAdapter = http,
          ),
        ),
      ],
      child: MaterialApp.router(theme: buildTheme(), routerConfig: router),
    ),
  );
  return http;
}

void main() {
  test('ProductRecommendations parses the API response', () {
    final r = ProductRecommendations.fromJson(
      _recs(related: [_p('a', 'A')], similar: [_p('b', 'B')]),
    );
    expect(r.related.single.categoryId, 'cat-1');
    expect(r.moreFromCategory, isEmpty);
    expect(r.category?.id, 'cat-1');
    expect(r.rootCategory?.name, 'New Cycles');
    expect(r.isEmpty, isFalse);
    expect(ProductRecommendations.fromJson(_recs()).isEmpty, isTrue);
  });

  testWidgets('shows only the non-empty sections', (tester) async {
    final http = await _pump(
      tester,
      (_) => jsonBody(
        _recs(
          related: [_p('a', 'Alpha Bike')],
          similar: [_p('b', 'Beta Bike')],
        ),
      ),
    );
    await tester.pump(); // loading skeleton
    expect(find.bySemanticsLabel('Loading recommendations'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Related Products'), findsOneWidget);
    expect(find.text('Similar Products'), findsOneWidget);
    expect(find.textContaining('More from'), findsNothing);
    expect(find.text('Alpha Bike'), findsOneWidget);
    expect(http.requests.single.path, '/products/cur/recommendations');
  });

  testWidgets('draws nothing when there are no recommendations', (
    tester,
  ) async {
    await _pump(tester, (_) => jsonBody(_recs()));
    await tester.pumpAndSettle();
    expect(find.text('Related Products'), findsNothing);
    expect(find.text('Retry'), findsNothing);
  });

  testWidgets('a failed request shows a small retry row and can recover', (
    tester,
  ) async {
    var fail = true;
    await _pump(
      tester,
      (_) => fail
          ? jsonBody({
              'error': {'code': 'server_error', 'message': 'boom'},
            }, 500)
          : jsonBody(_recs(related: [_p('a', 'Alpha Bike')])),
    );
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Alpha Bike'), findsOneWidget);
  });

  testWidgets('cards open product details; View All uses the category filter', (
    tester,
  ) async {
    final opened = <String>[];
    await _pump(
      tester,
      (_) => jsonBody(
        _recs(
          related: [_p('a', 'Alpha Bike')],
          more: [_p('c', 'Gamma Bike')],
          similar: [_p('b', 'Beta Bike')],
        ),
      ),
      opened: opened,
    );
    await tester.pumpAndSettle();
    expect(find.text('More from New Cycles'), findsOneWidget);

    await tester.tap(find.text('View All').at(0));
    await tester.pumpAndSettle();
    expect(opened.last, contains('categoryId=cat-1'));
    expect(opened.last, isNot(contains('type=')));
    (tester.state(find.byType(Navigator)) as NavigatorState).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('View All').at(1));
    await tester.pumpAndSettle();
    expect(opened.last, contains('categoryId=root-1'));
    (tester.state(find.byType(Navigator)) as NavigatorState).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('View All').at(2));
    await tester.pumpAndSettle();
    expect(opened.last, contains('type=new_cycle'));
    (tester.state(find.byType(Navigator)) as NavigatorState).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Alpha Bike'));
    await tester.pumpAndSettle();
    expect(opened.last, '/product/a');
  });
}
