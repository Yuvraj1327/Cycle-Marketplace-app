import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vendor_app/app/theme.dart';
import 'package:vendor_app/core/api/api_client.dart';
import 'package:vendor_app/core/external_launcher.dart';
import 'package:vendor_app/core/providers.dart';
import 'package:vendor_app/features/orders/models.dart';
import 'package:vendor_app/features/orders/screens.dart';

import 'detail_screens_test.dart' show orderJson;
import 'support/fakes.dart';

class _FakeLauncher implements ExternalLauncher {
  _FakeLauncher({this.succeeds = true});
  bool succeeds;
  final opened = <Uri>[];
  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return succeeds;
  }
}

Map<String, dynamic> _order(
  String status, {
  Map<String, dynamic>? address,
  bool gps = false,
}) {
  final j = orderJson(status);
  j['delivery_address'] =
      address ??
      {
        'recipient_name': 'Asha Rao',
        'phone': '+91 98000 00001',
        'address_line1': '12 MG Road',
        'address_line2': 'Camp',
        'landmark': 'Near the petrol pump',
        'city': 'Pune',
        'state': 'Maharashtra',
        'postal_code': '411001',
        if (gps) ...{'latitude': 18.52043, 'longitude': 73.856744},
      };
  return j;
}

Future<void> _open(
  WidgetTester tester,
  _FakeLauncher launcher,
  Map<String, dynamic> order,
) async {
  await tester.binding.setSurfaceSize(const Size(420, 2200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final http = StubAdapter(
    (o) => o.path.endsWith('/timeline') ? jsonBody([]) : jsonBody(order),
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        externalLauncherProvider.overrideWithValue(launcher),
        apiClientProvider.overrideWith(
          (ref) => ApiClient(
            baseUrl: 'http://x/api/v1',
            readToken: () async => 't',
            dio: Dio()..httpClientAdapter = http,
          ),
        ),
      ],
      child: MaterialApp(
        theme: buildTheme(),
        home: const OrderDetailScreen(id: 'v1'),
      ),
    ),
  );
  await tester.pumpAndSettle(const Duration(milliseconds: 100));
}

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.scrollUntilVisible(
    find.text(text),
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void main() {
  group('DeliveryDetails', () {
    test('reads every address part and the coordinates', () {
      final d = DeliveryDetails.fromMap({
        'recipient_name': ' Asha ',
        'phone': '+919800000001',
        'address_line1': '12 MG Road',
        'address_line2': 'Camp',
        'landmark': 'Petrol pump',
        'city': 'Pune',
        'state': 'Maharashtra',
        'postal_code': '411001',
        'latitude': 18.52043,
        'longitude': '73.856744',
      });
      expect(d.recipient, 'Asha');
      expect(
        d.addressText,
        '12 MG Road, Camp, Petrol pump, Pune, Maharashtra 411001',
      );
      expect(d.hasCoordinates, isTrue);
      expect(d.coordinatesText, '18.520430, 73.856744');
      expect(d.redacted, isFalse);
    });

    test(
      'no coordinates, half a pair or out-of-range values are not usable',
      () {
        expect(DeliveryDetails.fromMap({}).hasCoordinates, isFalse);
        expect(
          DeliveryDetails.fromMap({'latitude': 10}).hasCoordinates,
          isFalse,
        );
        expect(
          DeliveryDetails.fromMap({
            'latitude': 91,
            'longitude': 10,
          }).hasCoordinates,
          isFalse,
        );
        expect(
          DeliveryDetails.fromMap({
            'latitude': 'x',
            'longitude': 10,
          }).hasCoordinates,
          isFalse,
        );
        expect(DeliveryDetails.fromMap({}).coordinatesText, '');
      },
    );

    test(
      'maps link uses the coordinates when present, else the written address (no API key)',
      () {
        final gps = DeliveryDetails.fromMap({
          'latitude': 18.52043,
          'longitude': 73.856744,
          'address_line1': 'x',
        });
        expect(gps.mapsUri.host, 'www.google.com');
        expect(gps.mapsUri.queryParameters, {
          'api': '1',
          'query': '18.52043,73.856744',
        });
        expect(gps.mapsUri.queryParameters.keys, isNot(contains('key')));
        final text = DeliveryDetails.fromMap({
          'address_line1': '12 MG Road & Co',
          'city': 'Pune',
          'state': 'MH',
          'postal_code': '411001',
        });
        expect(
          text.mapsUri.queryParameters['query'],
          '12 MG Road & Co, Pune, MH 411001',
        );
        expect(
          text.mapsUri.toString(),
          contains('%26'),
        ); // special characters are encoded
      },
    );

    test('phone number becomes a clean tel: link; none when missing', () {
      expect(
        DeliveryDetails.fromMap({'phone': '+91 98000-00001'}).telUri.toString(),
        'tel:+919800000001',
      );
      expect(DeliveryDetails.fromMap({'phone': '  '}).telUri, isNull);
    });

    test('a redacted snapshot is recognised', () {
      final d = DeliveryDetails.fromMap({
        'redacted': true,
        'city': 'Pune',
        'state': 'MH',
      });
      expect(d.redacted, isTrue);
      expect(d.recipient, '');
    });
  });

  group('Deliver to card', () {
    testWidgets('shows the customer, phone and every address part', (
      tester,
    ) async {
      await _open(tester, _FakeLauncher(), _order('pending', gps: true));
      for (final t in [
        'Asha Rao',
        '+91 98000 00001',
        '12 MG Road',
        'Camp',
        'Near the petrol pump',
        'Pune',
        'Maharashtra',
        '411001',
      ]) {
        await tester.scrollUntilVisible(
          find.text(t),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.text('18.520430, 73.856744'), findsOneWidget);
      expect(find.text('Leave at gate'), findsNothing);
      expect(
        find.textContaining('Customer note: Leave at gate'),
        findsOneWidget,
      );
    });

    testWidgets('Open in Maps opens the coordinates in an external app', (
      tester,
    ) async {
      final l = _FakeLauncher();
      await _open(tester, l, _order('pending', gps: true));
      await _tap(tester, 'Open in Maps');
      expect(l.opened, hasLength(1));
      expect(l.opened.single.scheme, 'https');
      expect(l.opened.single.queryParameters['query'], '18.52043,73.856744');
    });

    testWidgets('Call Customer opens the dialer with a clean number', (
      tester,
    ) async {
      final l = _FakeLauncher();
      await _open(tester, l, _order('pending'));
      await _tap(tester, 'Call Customer');
      expect(l.opened.single.toString(), 'tel:+919800000001');
    });

    testWidgets(
      'without a map location it says so and offers an address search',
      (tester) async {
        final l = _FakeLauncher();
        await _open(tester, l, _order('pending'));
        await tester.scrollUntilVisible(
          find.textContaining('did not share a map location'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('GPS location'), findsNothing);
        expect(find.text('Open in Maps'), findsNothing);
        await _tap(tester, 'Search address in Maps');
        expect(
          l.opened.single.queryParameters['query'],
          '12 MG Road, Camp, Near the petrol pump, Pune, Maharashtra 411001',
        );
      },
    );

    testWidgets(
      'failing to open maps or the dialer shows a message, not a crash',
      (tester) async {
        final l = _FakeLauncher(succeeds: false);
        await _open(tester, l, _order('pending', gps: true));
        await _tap(tester, 'Open in Maps');
        expect(find.textContaining("Couldn't open a maps app"), findsOneWidget);
        ScaffoldMessenger.of(
          tester.element(find.byType(Scaffold).first),
        ).clearSnackBars();
        await tester.pumpAndSettle();
        await _tap(tester, 'Call Customer');
        expect(
          find.textContaining("Couldn't open the phone dialer"),
          findsOneWidget,
        );
      },
    );

    testWidgets('no phone number: no Call button', (tester) async {
      await _open(
        tester,
        _FakeLauncher(),
        _order(
          'pending',
          address: {
            'recipient_name': 'Asha Rao',
            'address_line1': '12 MG Road',
            'city': 'Pune',
            'state': 'MH',
            'postal_code': '411001',
          },
        ),
      );
      await tester.scrollUntilVisible(
        find.text('Search address in Maps'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Call Customer'), findsNothing);
    });

    testWidgets('Copy address puts the written address on the clipboard', (
      tester,
    ) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _open(tester, _FakeLauncher(), _order('pending', gps: true));
      await _tap(tester, 'Copy address');
      expect(
        copied,
        '12 MG Road, Camp, Near the petrol pump, Pune, Maharashtra 411001',
      );
      expect(find.text('Address copied'), findsOneWidget);
    });

    testWidgets('a rejected order hides the customer details and the actions', (
      tester,
    ) async {
      await _open(
        tester,
        _FakeLauncher(),
        _order(
          'rejected',
          address: {'redacted': true, 'city': 'Pune', 'state': 'MH'},
        ),
      );
      await tester.scrollUntilVisible(
        find.textContaining('no longer available'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Pune, MH'), findsOneWidget);
      for (final t in [
        'Call Customer',
        'Open in Maps',
        'Asha Rao',
        '+919800000001',
      ]) {
        expect(find.text(t), findsNothing, reason: t);
      }
    });
  });
}
