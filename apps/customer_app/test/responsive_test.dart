import 'package:customer_app/app/app.dart';
import 'package:customer_app/core/api/api_client.dart';
import 'package:customer_app/core/providers.dart';
import 'package:customer_app/features/onboarding/onboarding_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/fakes.dart';

/// Renders every reachable screen on small / medium / large phones and a tablet, at normal and enlarged
/// text, and fails on any layout exception (RenderFlex overflow, unbounded constraints, …).
const _sizes = <Size>[
  Size(320, 568), // small phone
  Size(360, 640),
  Size(393, 852), // medium
  Size(430, 932), // large
  Size(768, 1024), // tablet
  Size(844, 390), // landscape phone
];
const _scales = [1.0, 1.5];
const _signedOut = ['/login', '/register', '/forgot-password'];
const _signedIn = [
  '/home',
  '/categories',
  '/services',
  '/wishlist',
  '/profile',
  '/search',
  '/products',
  '/cart',
  '/checkout',
  '/orders',
  '/bookings',
  '/addresses',
  '/address-form',
  '/notifications',
  '/profile/edit',
  '/settings',
  '/settings/password',
  '/support',
  '/support/new',
];

Future<void> _pump(
  WidgetTester tester,
  Size size,
  double scale, {
  required bool signedIn,
}) async {
  _collectErrors();
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final a = FakeAuthService(token: signedIn ? 'tok-1' : null);
  final http = StubAdapter(
    (o) => switch (o.path) {
      '/auth/me' => jsonBody(meJson()),
      '/cart' => jsonBody({'id': 'c', 'items': [], 'summary': {}}),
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
        authServiceProvider.overrideWithValue(a),
        apiClientProvider.overrideWith(
          (ref) => ApiClient(
            baseUrl: 'http://x/api/v1',
            readToken: a.accessToken,
            dio: Dio()..httpClientAdapter = http,
          ),
        ),
      ],
      child: const CustomerApp(),
    ),
  );
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

/// Layout errors collected while a test runs (the first one is reported with the widget that caused it).
final _errors = <FlutterErrorDetails>[];
void Function(FlutterErrorDetails)? _original;

void _collectErrors() {
  _errors.clear();
  _original = FlutterError.onError;
  FlutterError.onError = (d) => _errors.add(d);
  addTearDown(() => FlutterError.onError = _original);
}

void _noLayoutError(WidgetTester tester, String path) {
  tester.takeException();
  if (_errors.isEmpty) return;
  FlutterError.onError =
      _original; // hand the framework its own handler back before failing
  final text = _errors.first.toString();
  final where = RegExp(
    r'(lib/\S+\.dart:\d+)',
  ).allMatches(text).map((m) => m.group(1)).toSet().take(4).join(' <- ');
  final msg =
      RegExp(r'A RenderFlex[^\n]*').firstMatch(text)?.group(0) ??
      text.split('\n').first;
  final n = _errors.length;
  _errors.clear();
  fail('$path: $msg @ $where ($n error(s))');
}

void main() {
  for (final size in _sizes) {
    for (final scale in _scales) {
      final tag =
          '${size.width.toInt()}x${size.height.toInt()} @${scale}x text';
      testWidgets('signed-out screens fit on $tag', (tester) async {
        await _pump(tester, size, scale, signedIn: false);
        for (final path in _signedOut) {
          GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
          await tester.pumpAndSettle(const Duration(milliseconds: 100));
          _noLayoutError(tester, path);
        }
      });
      testWidgets('signed-in screens fit on $tag', (tester) async {
        await _pump(tester, size, scale, signedIn: true);
        for (final path in _signedIn) {
          GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
          await tester.pumpAndSettle(const Duration(milliseconds: 100));
          _noLayoutError(tester, path);
        }
      });
    }
  }
}
