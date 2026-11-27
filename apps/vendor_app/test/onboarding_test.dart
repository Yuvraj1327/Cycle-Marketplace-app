import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vendor_app/app/app.dart';
import 'package:vendor_app/app/router.dart';
import 'package:vendor_app/core/api/api_client.dart';
import 'package:vendor_app/core/auth/auth_controller.dart';
import 'package:vendor_app/core/providers.dart';
import 'package:vendor_app/features/onboarding/onboarding_store.dart';
import 'package:vendor_app/features/onboarding/onboarding_widgets.dart';

import 'support/fakes.dart';

Future<MemoryOnboardingStore> pumpFirstRun(
  WidgetTester tester, {
  Size size = const Size(420, 900),
  bool completed = false,
}) async {
  final store = MemoryOnboardingStore(completed: completed);
  final auth = FakeAuthService(token: null);
  final http = StubAdapter((o) => jsonBody({'items': []}));
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        onboardingStoreProvider.overrideWithValue(store),
        authServiceProvider.overrideWithValue(auth),
        imageStorageProvider.overrideWithValue(FakeImageStorage()),
        apiClientProvider.overrideWith(
          (ref) => ApiClient(
            baseUrl: 'http://x/api/v1',
            readToken: auth.accessToken,
            dio: Dio()..httpClientAdapter = http,
          ),
        ),
      ],
      child: const VendorApp(),
    ),
  );
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
  return store;
}

Finder get primary => find.byKey(const Key('onboarding-primary'));
Finder get skip => find.byKey(const Key('onboarding-skip'));

void main() {
  group('redirectFor', () {
    const out = AuthState(AuthStatus.signedOut);
    test('first run: signed-out vendors are sent to the intro', () {
      expect(redirectFor(out, '/login', onboardingDone: false), '/welcome');
      expect(redirectFor(out, '/dashboard', onboardingDone: false), '/welcome');
      expect(redirectFor(out, '/welcome', onboardingDone: false), isNull);
    });
    test('after the intro it is never shown again', () {
      expect(redirectFor(out, '/welcome'), '/login');
      expect(redirectFor(out, '/login'), isNull);
    });
    test('the intro never hides the splash while auth is resolving', () {
      expect(
        redirectFor(
          const AuthState.unknown(),
          '/splash',
          onboardingDone: false,
        ),
        isNull,
      );
    });
  });

  testWidgets('first launch shows all five pages in order, then login', (
    tester,
  ) async {
    final store = await pumpFirstRun(tester);
    expect(find.byType(OnboardingArtwork), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);

    for (var i = 0; i < onboardingPages.length; i++) {
      final p = onboardingPages[i];
      expect(
        find.bySemanticsLabel('${p.title}. ${p.subtitle}'),
        findsOneWidget,
        reason: 'page ${i + 1} shows ${p.title}',
      );
      if (i < onboardingPages.length - 1) {
        expect(skip, findsOneWidget);
        await tester.tap(primary);
        await tester.pumpAndSettle();
      }
    }
    expect(find.text('Get Started'), findsOneWidget);
    expect(store.isCompleted, isFalse, reason: 'not saved until finished');

    await tester.tap(primary);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(store.isCompleted, isTrue);
    expect(find.text('Sign in to your business'), findsOneWidget);
  });

  testWidgets('swiping moves between pages', (tester) async {
    await pumpFirstRun(tester);
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(
      find.bySemanticsLabel(
        '${onboardingPages[1].title}. ${onboardingPages[1].subtitle}',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Skip saves completion and opens login', (tester) async {
    final store = await pumpFirstRun(tester);
    await tester.tap(skip);
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    expect(store.isCompleted, isTrue);
    expect(find.text('Sign in to your business'), findsOneWidget);
  });

  testWidgets('later launches go straight to login', (tester) async {
    await pumpFirstRun(tester, completed: true);
    expect(find.byType(OnboardingArtwork), findsNothing);
    expect(find.text('Sign in to your business'), findsOneWidget);
  });

  for (final size in const [
    Size(320, 568), // small phone
    Size(360, 640),
    Size(390, 844),
    Size(412, 915),
    Size(430, 932),
    Size(768, 1024), // tablet
    Size(844, 390), // landscape phone
  ]) {
    testWidgets('lays out without overflow on ${size.width}x${size.height}', (
      tester,
    ) async {
      await pumpFirstRun(tester, size: size);
      expect(tester.takeException(), isNull);
      final box = tester.getSize(find.byType(OnboardingArtwork));
      expect(box.width, greaterThan(0));
      expect(box.height, greaterThan(0));
      // The artwork keeps its own proportions (no stretch).
      final img = tester.getSize(find.byType(Image));
      expect(img.width / img.height, closeTo(onboardingImageAspect, 0.01));
      // Controls are always on screen.
      expect(tester.getBottomLeft(primary).dy, lessThanOrEqualTo(size.height));
    });
  }
}
