import 'dart:convert';
import 'dart:typed_data';

import 'package:customer_app/app/theme.dart';
import 'package:customer_app/core/api/api_client.dart';
import 'package:customer_app/core/auth/auth_controller.dart';
import 'package:customer_app/core/auth/auth_service.dart';
import 'package:customer_app/core/providers.dart';
import 'package:customer_app/features/reviews/models.dart';
import 'package:customer_app/features/reviews/reviews_section.dart';
import 'package:customer_app/features/reviews/write_review_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/fakes.dart';

Map<String, dynamic> _review(
  String id, {
  int rating = 5,
  String body = 'Great bike',
  List<Map<String, String>> images = const [],
  bool edited = false,
}) => {
  'id': id,
  'product_id': 'prod-1',
  'order_item_id': 'item-1',
  'rating': rating,
  'body': body,
  'images': images,
  'reviewer_name': 'Asha K.',
  'verified_purchase': true,
  'edited': edited,
  'created_at': '2026-12-10T10:00:00+00:00',
  'updated_at': '2026-12-10T10:00:00+00:00',
};

Map<String, dynamic> _page(
  List<Map<String, dynamic>> items, {
  int page = 1,
  int pages = 1,
  int total = 0,
}) => {
  'items': items,
  'total': total == 0 ? items.length : total,
  'page': page,
  'limit': 5,
  'pages': pages,
  'summary': {
    'average_rating': 4.5,
    'review_count': total == 0 ? items.length : total,
    'distribution': {'1': 0, '2': 0, '3': 1, '4': 0, '5': 1},
  },
};

class _FakeImages implements ImageStorage {
  final uploads = <String>[];
  @override
  Future<String> uploadBookingImage({
    required String userId,
    required String bookingId,
    required List<int> bytes,
    required String extension,
    required String contentType,
  }) => throw UnimplementedError();
  @override
  Future<String> uploadReviewImage({
    required String userId,
    required String orderItemId,
    required List<int> bytes,
    required String extension,
    required String contentType,
  }) async {
    final path = '$userId/$orderItemId/up${uploads.length}.$extension';
    uploads.add(path);
    return path;
  }
}

ProviderScope _scope(
  StubAdapter http,
  Widget child, {
  _FakeImages? images,
  bool signedIn = true,
}) => ProviderScope(
  overrides: [
    currentUserIdProvider.overrideWithValue(signedIn ? 'u1' : null),
    imageStorageProvider.overrideWithValue(images ?? _FakeImages()),
    apiClientProvider.overrideWith(
      (ref) => ApiClient(
        baseUrl: 'http://x/api/v1',
        readToken: () async => 'tok',
        dio: Dio()..httpClientAdapter = http,
      ),
    ),
  ],
  child: child,
);

Future<void> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(393 * 3, 852 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  test('models parse the API responses', () {
    final p = ProductReviewsPage.fromJson(
      _page([
        _review(
          'r1',
          images: [
            {'path': 'u/i/a.jpg', 'url': 'http://x/a.jpg'},
          ],
        ),
      ]),
    );
    expect(p.page.items.single.images.single.url, 'http://x/a.jpg');
    expect(p.summary.average, 4.5);
    expect(p.summary.countFor(5), 1);
    expect(p.summary.countFor(1), 0);
    final canWrite = MyProductReview.fromJson({
      'review': null,
      'eligible_order_item_id': 'i1',
    });
    expect(canWrite.canWrite, isTrue);
    expect(
      MyProductReview.fromJson({
        'review': null,
        'eligible_order_item_id': null,
      }).canWrite,
      isFalse,
    );
    expect(
      MyProductReview.fromJson({
        'review': _review('r'),
        'eligible_order_item_id': null,
      }).canWrite,
      isFalse,
    );
  });

  group('ProductReviewsSection', () {
    Future<StubAdapter> pump(
      WidgetTester tester, {
      required ResponseBody Function(RequestOptions) reviews,
      Map<String, dynamic>? mine,
      bool signedIn = true,
      List<Object?>? pushed,
    }) async {
      await _phone(tester);
      final http = StubAdapter((o) {
        if (o.path == '/products/prod-1/reviews') return reviews(o);
        if (o.path == '/products/prod-1/reviews/mine') {
          return jsonBody(
            mine ?? {'review': null, 'eligible_order_item_id': null},
          );
        }
        return jsonBody({});
      });
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(
              body: SingleChildScrollView(
                child: ProductReviewsSection(
                  productId: 'prod-1',
                  productName: 'Trail Bike',
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/review',
            builder: (_, s) {
              pushed?.add(s.extra);
              return const Scaffold(body: Text('editor'));
            },
          ),
        ],
      );
      await tester.pumpWidget(
        _scope(
          http,
          MaterialApp.router(theme: buildTheme(), routerConfig: router),
          signedIn: signedIn,
        ),
      );
      await tester.pump();
      return http;
    }

    testWidgets(
      'shows average, count, distribution, reviews, photos and the verified badge',
      (tester) async {
        await pump(
          tester,
          reviews: (_) => jsonBody(
            _page([
              _review(
                'r1',
                rating: 5,
                body: 'Smooth ride',
                images: [
                  {'path': 'u/i/a.jpg', 'url': 'http://x/a.jpg'},
                ],
              ),
              _review('r2', rating: 3, body: 'Okay value', edited: true),
            ]),
          ),
        );
        expect(find.bySemanticsLabel('Loading reviews'), findsOneWidget);
        await tester.pumpAndSettle();
        expect(find.text('Ratings & Reviews'), findsOneWidget);
        expect(find.text('4.5'), findsOneWidget);
        expect(find.text('2 reviews'), findsOneWidget);
        expect(find.text('Smooth ride'), findsOneWidget);
        expect(find.text('Okay value'), findsOneWidget);
        expect(find.text('Verified Purchase'), findsNWidgets(2));
        expect(find.textContaining('Edited'), findsOneWidget);
        expect(find.text('Asha K.'), findsNWidgets(2));
        expect(find.text('Load more reviews'), findsNothing);
        expect(find.text('Write a Review'), findsNothing); // not eligible
      },
    );

    testWidgets('Load more appends the next page', (tester) async {
      final http = await pump(
        tester,
        reviews: (o) => '${o.queryParameters['page']}' == '2'
            ? jsonBody(
                _page(
                  [_review('r3', body: 'Second page review')],
                  page: 2,
                  pages: 2,
                  total: 2,
                ),
              )
            : jsonBody(
                _page(
                  [_review('r1', body: 'First page review')],
                  pages: 2,
                  total: 2,
                ),
              ),
      );
      await tester.pumpAndSettle();
      expect(find.text('First page review'), findsOneWidget);
      await tester.ensureVisible(find.text('Load more reviews'));
      await tester.tap(find.text('Load more reviews'));
      await tester.pumpAndSettle();
      expect(find.text('First page review'), findsOneWidget);
      expect(find.text('Second page review'), findsOneWidget);
      expect(find.text('Load more reviews'), findsNothing);
      expect(
        http.requests
            .where((r) => r.path == '/products/prod-1/reviews')
            .map((r) => r.queryParameters['page']),
        ['1', '2'],
      );
    });

    testWidgets('no reviews: honest empty state and no fake ratings', (
      tester,
    ) async {
      await pump(
        tester,
        reviews: (_) => jsonBody({
          ..._page([]),
          'summary': {
            'average_rating': 0,
            'review_count': 0,
            'distribution': {},
          },
        }),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('No reviews yet'), findsOneWidget);
      expect(find.text('Verified Purchase'), findsNothing);
      expect(
        find.textContaining('reviews'),
        findsWidgets,
      ); // only the empty-state wording
      expect(find.text('0.0'), findsNothing);
    });

    testWidgets(
      'Write a Review appears only for an eligible order item and opens the editor',
      (tester) async {
        final pushed = <Object?>[];
        await pump(
          tester,
          reviews: (_) => jsonBody(_page([])),
          mine: {'review': null, 'eligible_order_item_id': 'item-1'},
          pushed: pushed,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Write a Review'));
        await tester.pumpAndSettle();
        expect(find.text('editor'), findsOneWidget);
        final t = pushed.single! as ReviewTarget;
        expect(t.orderItemId, 'item-1');
        expect(t.productName, 'Trail Bike');
        expect(t.existing, isNull);
      },
    );

    testWidgets('an existing review offers Edit instead', (tester) async {
      final pushed = <Object?>[];
      await pump(
        tester,
        reviews: (_) => jsonBody(_page([_review('mine')])),
        mine: {'review': _review('mine'), 'eligible_order_item_id': null},
        pushed: pushed,
      );
      await tester.pumpAndSettle();
      expect(find.text('Write a Review'), findsNothing);
      await tester.tap(find.text('Edit your review'));
      await tester.pumpAndSettle();
      expect((pushed.single! as ReviewTarget).existing?.id, 'mine');
    });

    testWidgets(
      'signed-out visitors can read reviews but never see the review buttons',
      (tester) async {
        final http = await pump(
          tester,
          reviews: (_) => jsonBody(_page([_review('r1')])),
          signedIn: false,
          mine: {'review': null, 'eligible_order_item_id': 'item-1'},
        );
        await tester.pumpAndSettle();
        expect(find.text('Great bike'), findsOneWidget);
        expect(find.text('Write a Review'), findsNothing);
        expect(http.requests.any((r) => r.path.endsWith('/mine')), isFalse);
      },
    );

    testWidgets('a failed request shows Retry and recovers', (tester) async {
      var fail = true;
      await pump(
        tester,
        reviews: (_) => fail
            ? jsonBody({
                'error': {'code': 'server_error', 'message': 'boom'},
              }, 500)
            : jsonBody(_page([_review('r1', body: 'Recovered review')])),
      );
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Recovered review'), findsOneWidget);
    });
  });

  group('WriteReviewScreen', () {
    late StubAdapter http;
    late _FakeImages images;
    Object? popped = 'unset';

    Future<void> open(
      WidgetTester tester,
      ReviewTarget target, {
      ResponseBody Function(RequestOptions)? api,
      PhotoPicker? picker,
    }) async {
      await _phone(tester);
      popped = 'unset';
      images = _FakeImages();
      http = StubAdapter(api ?? (o) => jsonBody(_review('new')));
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: Text('home')),
          ),
          GoRoute(
            path: '/review',
            builder: (_, s) => WriteReviewScreen(
              target: s.extra! as ReviewTarget,
              pickPhotos: picker ?? (_, _) async => [],
            ),
          ),
        ],
      );
      await tester.pumpWidget(
        _scope(
          http,
          MaterialApp.router(theme: buildTheme(), routerConfig: router),
          images: images,
        ),
      );
      await tester.pumpAndSettle();
      router.push<bool>('/review', extra: target).then((v) => popped = v);
      await tester.pumpAndSettle();
    }

    const target = ReviewTarget(
      orderItemId: 'item-1',
      productName: 'Trail Bike',
    );
    Future<void> star(WidgetTester tester, int n) async {
      await tester.tap(find.bySemanticsLabel('$n star${n == 1 ? '' : 's'}'));
      await tester.pump();
    }

    Map<String, dynamic> sent() =>
        jsonDecode(
              http.requests.last.data is String
                  ? http.requests.last.data as String
                  : jsonEncode(http.requests.last.data),
            )
            as Map<String, dynamic>;

    testWidgets('rating and text are required; nothing is sent while invalid', (
      tester,
    ) async {
      await open(tester, target);
      await tester.tap(find.text('Submit review'));
      await tester.pumpAndSettle();
      expect(find.text('Please choose a star rating.'), findsOneWidget);
      expect(
        find.text('Please write a few words about the product.'),
        findsOneWidget,
      );
      await star(tester, 4);
      await tester.enterText(find.byType(TextField), 'ok');
      await tester.tap(find.text('Submit review'));
      await tester.pumpAndSettle();
      expect(find.text('Please choose a star rating.'), findsNothing);
      expect(
        find.text('Please write a few words about the product.'),
        findsOneWidget,
      );
      expect(http.requests, isEmpty);
    });

    testWidgets('submits a new review, then confirms', (tester) async {
      await open(tester, target);
      await star(tester, 5);
      await tester.enterText(
        find.byType(TextField),
        '  Smooth ride and solid frame.  ',
      );
      await tester.tap(find.text('Submit review'));
      await tester.pumpAndSettle();
      expect(http.requests.single.method, 'POST');
      expect(http.requests.single.path, '/reviews');
      expect(sent(), {
        'order_item_id': 'item-1',
        'rating': 5,
        'body': 'Smooth ride and solid frame.',
        'image_paths': [],
      });
      expect(find.text('Thank you!'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(popped, true);
    });

    testWidgets('photos: preview, remove, 2-photo cap, upload then submit', (
      tester,
    ) async {
      var picks = 0;
      await open(
        tester,
        target,
        picker: (_, slots) async {
          picks++;
          return List.generate(
            slots,
            (i) => ReviewPhoto('p$picks$i.png', Uint8List.fromList(_png)),
          );
        },
      );
      expect(find.byType(Image), findsNothing);
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(2)); // previews
      expect(find.text('Add'), findsNothing); // 2 of 2: the add tile is gone
      await tester.tap(find.bySemanticsLabel('Remove photo').first);
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
      await star(tester, 4);
      await tester.enterText(
        find.byType(TextField),
        'Looks great in the photo',
      );
      await tester.tap(find.text('Submit review'));
      await tester.pumpAndSettle();
      expect(images.uploads, ['u1/item-1/up0.png']);
      expect(sent()['image_paths'], ['u1/item-1/up0.png']);
    });

    testWidgets('editing PATCHes the existing review and can drop a photo', (
      tester,
    ) async {
      final existing = Review.fromJson(
        _review(
          'rev-9',
          rating: 3,
          body: 'Old text here',
          images: [
            {'path': 'u1/item-1/old1.jpg', 'url': 'http://x/1.jpg'},
            {'path': 'u1/item-1/old2.jpg', 'url': 'http://x/2.jpg'},
          ],
        ),
      );
      await open(
        tester,
        ReviewTarget(
          orderItemId: 'item-1',
          productName: 'Trail Bike',
          existing: existing,
        ),
      );
      expect(find.text('Edit your review'), findsOneWidget);
      expect(find.text('Old text here'), findsOneWidget);
      expect(find.text('Add'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Remove photo').first);
      await tester.pumpAndSettle();
      await star(tester, 5);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(http.requests.single.method, 'PATCH');
      expect(http.requests.single.path, '/reviews/rev-9');
      expect(sent(), {
        'rating': 5,
        'body': 'Old text here',
        'image_paths': ['u1/item-1/old2.jpg'],
      });
      expect(find.text('Review updated'), findsOneWidget);
    });

    testWidgets('a backend refusal is shown and nothing is closed', (
      tester,
    ) async {
      await open(
        tester,
        target,
        api: (_) => jsonBody({
          'error': {
            'code': 'review_not_eligible',
            'message': 'You can review this item once it has been delivered.',
          },
        }, 409),
      );
      await star(tester, 5);
      await tester.enterText(find.byType(TextField), 'Trying anyway');
      await tester.tap(find.text('Submit review'));
      await tester.pumpAndSettle();
      expect(
        find.text('You can review this item once it has been delivered.'),
        findsOneWidget,
      );
      expect(find.text('Thank you!'), findsNothing);
      expect(popped, 'unset');
    });
  });

  group('OrderItemReviewAction', () {
    Future<void> pump(
      WidgetTester tester,
      List<Map<String, dynamic>> status,
    ) async {
      await _phone(tester);
      final http = StubAdapter(
        (o) => o.path == '/orders/o1/review-status'
            ? jsonBody(status)
            : jsonBody({}),
      );
      await tester.pumpWidget(
        _scope(
          http,
          MaterialApp(
            theme: buildTheme(),
            home: const Scaffold(
              body: OrderItemReviewAction(
                orderId: 'o1',
                orderItemId: 'item-1',
                productName: 'Trail Bike',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Map<String, dynamic> row({
      bool can = false,
      Map<String, dynamic>? review,
    }) => {
      'order_item_id': 'item-1',
      'product_id': 'prod-1',
      'product_name': 'Trail Bike',
      'can_review': can,
      'reason': can
          ? null
          : 'You can review this item once it has been delivered.',
      'review': review,
    };

    testWidgets('delivered item: Write a Review', (tester) async {
      await pump(tester, [row(can: true)]);
      expect(find.text('Write a Review'), findsOneWidget);
    });
    testWidgets('reviewed item: stars and Edit review', (tester) async {
      await pump(tester, [row(review: _review('r1'))]);
      expect(find.text('Edit review'), findsOneWidget);
      expect(find.text('Write a Review'), findsNothing);
    });
    testWidgets('pending / cancelled / undelivered item: no button at all', (
      tester,
    ) async {
      await pump(tester, [row()]);
      expect(find.text('Write a Review'), findsNothing);
      expect(find.text('Edit review'), findsNothing);
    });
  });
}

// 1x1 transparent PNG
const _png = <int>[
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0xF8,
  0xFF,
  0xFF,
  0x3F,
  0x00,
  0x05,
  0xFE,
  0x02,
  0xFE,
  0xA7,
  0x35,
  0x81,
  0x84,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];
