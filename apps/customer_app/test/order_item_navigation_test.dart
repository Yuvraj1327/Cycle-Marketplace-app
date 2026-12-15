import 'package:customer_app/app/theme.dart';
import 'package:customer_app/core/api/api_client.dart';
import 'package:customer_app/core/providers.dart';
import 'package:customer_app/features/orders/screens.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/fakes.dart';

Map<String, dynamic> _item(String id, String name, String? productId) => {
  'id': id,
  'product_id': productId,
  'product_name': name,
  'unit_price': 10000,
  'quantity': 1,
  'line_total': 10000,
};

Future<void> _open(
  WidgetTester tester,
  List<Map<String, dynamic>> items,
) async {
  tester.view.physicalSize = const Size(480 * 3, 1200 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final http = StubAdapter((o) {
    return switch (o.path) {
      '/orders/o1' => jsonBody({
        'id': 'o1',
        'order_number': 'ORD-00000002',
        'status': 'completed',
        'payment_method': 'online',
        'payment_status': 'successful',
        'subtotal': 20000,
        'delivery_charge': 0,
        'discount_amount': 0,
        'total_amount': 20000,
        'item_count': 2,
        'vendor_count': 1,
        'created_at': '2026-12-05T00:00:00+00:00',
        'delivery_address': {'city': 'Bhopal'},
        'can_cancel': false,
        'vendor_orders': [
          {
            'id': 'vo1',
            'vendor_order_number': 'VO-1',
            'vendor_name': 'Business name',
            'status': 'delivered',
            'total_amount': 20000,
            'items': items,
          },
        ],
      }),
      '/orders/o1/review-status' || '/orders/o1/payment' => jsonBody([]),
      _ => jsonBody({
        'order_id': 'o1',
        'status': 'completed',
        'vendor_orders': [],
        'timeline': [],
      }),
    };
  });
  final router = GoRouter(
    initialLocation: '/orders/o1',
    routes: [
      GoRoute(
        path: '/orders/:id',
        builder: (_, s) => OrderDetailScreen(id: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/product/:id',
        builder: (_, s) =>
            Scaffold(body: Text('product page ${s.pathParameters['id']}')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWith(
          (ref) => ApiClient(
            baseUrl: 'http://x/api/v1',
            readToken: () async => 'tok',
            dio: Dio()..httpClientAdapter = http,
          ),
        ),
      ],
      child: MaterialApp.router(theme: buildTheme(), routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('tapping an order item opens that product page', (tester) async {
    await _open(tester, [
      _item('i1', 'Trail Bike', 'prod-7'),
      _item('i2', 'Helmet', 'prod-8'),
    ]);
    await tester.scrollUntilVisible(
      find.text('Helmet'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Helmet'));
    await tester.pumpAndSettle();
    expect(find.text('product page prod-8'), findsOneWidget);
  });

  testWidgets('an item whose product no longer exists is not tappable', (
    tester,
  ) async {
    await _open(tester, [_item('i1', 'Old Bike', null)]);
    await tester.scrollUntilVisible(
      find.text('Old Bike'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Old Bike'));
    await tester.pumpAndSettle();
    expect(find.textContaining('product page'), findsNothing);
    expect(find.text('Old Bike'), findsOneWidget);
  });
}
