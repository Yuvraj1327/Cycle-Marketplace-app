import 'dart:async';

import 'package:customer_app/app/theme.dart';
import 'package:customer_app/core/api/api_client.dart';
import 'package:customer_app/core/auth/auth_controller.dart';
import 'package:customer_app/core/location/location_service.dart';
import 'package:customer_app/core/providers.dart';
import 'package:customer_app/features/addresses/screens.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/fakes.dart';

class _FakeLocation implements LocationService {
  _FakeLocation(this.next);
  Future<DetectedAddress> Function() next;
  int detects = 0, appSettings = 0, locationSettings = 0;
  @override
  Future<DetectedAddress> detectAddress() {
    detects++;
    return next();
  }

  @override
  Future<void> openAppSettings() async => appSettings++;
  @override
  Future<void> openLocationSettings() async => locationSettings++;
}

const _bhopalGps = DetectedAddress(
  line1: '12 MP Nagar Road',
  line2: 'Zone 1',
  city: 'Bhopal',
  state: 'Madhya Pradesh',
  postalCode: '462011',
  latitude: 23.233333,
  longitude: 77.433333,
);

const _bhopal = DetectedAddress(
  line1: '12 MP Nagar Road',
  line2: 'Zone 1',
  city: 'Bhopal',
  state: 'Madhya Pradesh',
  postalCode: '462011',
);

Map<String, dynamic> _saved(Map<String, dynamic> body) => {
  'id': 'a1',
  'is_default': false,
  'country': 'India',
  ...body,
};

Future<StubAdapter> _open(
  WidgetTester tester,
  _FakeLocation location, {
  String? addressId,
  List<Map<String, dynamic>> existing = const [],
}) async {
  tester.view.physicalSize = const Size(393 * 3, 1000 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final http = StubAdapter((o) {
    if (o.method == 'POST' && o.path == '/addresses') {
      return jsonBody(_saved(o.data as Map<String, dynamic>), 201);
    }
    if (o.method == 'PUT' && o.path == '/addresses/$addressId') {
      return jsonBody(_saved(o.data as Map<String, dynamic>));
    }
    return jsonBody(existing);
  });
  final router = GoRouter(
    initialLocation: '/form',
    routes: [
      GoRoute(
        path: '/form',
        builder: (_, _) => AddressFormScreen(addressId: addressId),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentUserIdProvider.overrideWithValue('u1'),
        locationServiceProvider.overrideWithValue(location),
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
  return http;
}

Finder _field(String label) => find.widgetWithText(TextFormField, label);
String _text(WidgetTester tester, String label) =>
    tester.widget<TextFormField>(_field(label)).controller!.text;

/// Brings [f] fully into the viewport (scrollUntilVisible alone stops as soon as any part of the widget is built).
Future<void> _scrollTo(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(
    f,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  final dy = tester.getCenter(f).dy;
  final height = tester.view.physicalSize.height / tester.view.devicePixelRatio;
  if (dy > height - 120) {
    await tester.drag(find.byType(ListView).first, Offset(0, -(dy - 400)));
    await tester.pumpAndSettle();
  }
}

Future<void> _tapDetect(WidgetTester tester) async {
  await tester.tap(find.text('Use Current Location'));
  await tester.pumpAndSettle();
}

void main() {
  group('addressFromPlacemarks', () {
    test('maps a normal Indian placemark', () {
      final d = addressFromPlacemarks(const [
        PlacemarkParts(
          street: '12 MP Nagar Road',
          subLocality: 'Zone 1',
          locality: 'Bhopal',
          administrativeArea: 'Madhya Pradesh',
          postalCode: '462011',
        ),
      ]);
      expect(
        [d.line1, d.line2, d.city, d.state, d.postalCode],
        ['12 MP Nagar Road', 'Zone 1', 'Bhopal', 'Madhya Pradesh', '462011'],
      );
    });
    test(
      'ignores plus codes, falls back to name and to the district for the city',
      () {
        final d = addressFromPlacemarks(const [
          PlacemarkParts(
            street: '7JMF+9X',
            name: 'Shanti Nagar',
            subAdministrativeArea: 'Sehore',
            administrativeArea: 'Madhya Pradesh',
            postalCode: '466001',
          ),
        ]);
        expect(d.line1, 'Shanti Nagar');
        expect(d.city, 'Sehore');
      },
    );
    test(
      'does not repeat the area as the street and drops invalid PIN codes',
      () {
        final d = addressFromPlacemarks(const [
          PlacemarkParts(
            street: 'Zone 1',
            subLocality: 'Zone 1',
            locality: 'Bhopal',
            postalCode: '0123',
          ),
        ]);
        expect(d.line1, '');
        expect(d.line2, 'Zone 1');
        expect(d.postalCode, '');
      },
    );
    test('picks the most complete placemark; empty input is empty', () {
      final d = addressFromPlacemarks(const [
        PlacemarkParts(locality: 'Bhopal'),
        PlacemarkParts(
          street: 'MP Nagar',
          locality: 'Bhopal',
          administrativeArea: 'MP',
          postalCode: '462011',
        ),
      ]);
      expect(d.line1, 'MP Nagar');
      expect(addressFromPlacemarks(const []).isEmpty, isTrue);
    });
  });

  group('Add address: Use Current Location', () {
    testWidgets(
      'is at the top, and location is never requested until it is tapped',
      (tester) async {
        final loc = _FakeLocation(() async => _bhopal);
        await _open(tester, loc);
        expect(find.text('Use Current Location'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('Use Current Location')).dy,
          lessThan(tester.getTopLeft(_field('Label (e.g. Home, Work)')).dy),
        );
        expect(loc.detects, 0);
      },
    );

    testWidgets('not shown when editing an existing address', (tester) async {
      await _open(tester, _FakeLocation(() async => _bhopal), addressId: 'a1');
      expect(find.text('Use Current Location'), findsNothing);
    });

    testWidgets('shows a loading state, then fills the five fields', (
      tester,
    ) async {
      final done = Completer<DetectedAddress>();
      final loc = _FakeLocation(() => done.future);
      await _open(tester, loc);
      await tester.tap(find.text('Use Current Location'));
      await tester.pump();
      expect(find.text('Detecting your location…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Detecting your location…'));
      await tester.pump();
      expect(
        loc.detects,
        1,
        reason: 'a second tap while detecting does nothing',
      );
      done.complete(_bhopal);
      await tester.pumpAndSettle();
      expect(find.text('Use Current Location'), findsOneWidget);
      expect(
        find.textContaining('Location detected. Please check'),
        findsOneWidget,
      );
      expect(_text(tester, 'House / street'), '12 MP Nagar Road');
      expect(_text(tester, 'Area / locality (optional)'), 'Zone 1');
      expect(_text(tester, 'City'), 'Bhopal');
      expect(_text(tester, 'State'), 'Madhya Pradesh');
      expect(_text(tester, 'PIN code'), '462011');
    });

    testWidgets(
      'detected fields are editable and the edited values are what gets saved',
      (tester) async {
        final http = await _open(tester, _FakeLocation(() async => _bhopal));
        await _tapDetect(tester);
        await tester.enterText(
          _field('House / street'),
          'Flat 4B, 12 MP Nagar Road',
        );
        await tester.enterText(_field('Recipient name'), 'Asha');
        await tester.enterText(_field('Mobile number'), '9876543210');
        await tester.ensureVisible(find.text('Save address'));
        await tester.tap(find.text('Save address'));
        await tester.pumpAndSettle();
        final post = http.requests.firstWhere((r) => r.method == 'POST');
        expect(
          post.data,
          containsPair('address_line1', 'Flat 4B, 12 MP Nagar Road'),
        );
        expect(post.data, containsPair('city', 'Bhopal'));
        expect(post.data, containsPair('postal_code', '462011'));
        expect(post.data, containsPair('address_type', 'both'));
        expect(
          (post.data as Map).keys,
          isNot(contains('latitude')),
        ); // this fake fix has no GPS position, so nothing is sent
      },
    );

    testWidgets('partial results fill what exists and name what is missing', (
      tester,
    ) async {
      await _open(
        tester,
        _FakeLocation(
          () async =>
              const DetectedAddress(city: 'Bhopal', state: 'Madhya Pradesh'),
        ),
      );
      await _tapDetect(tester);
      expect(_text(tester, 'City'), 'Bhopal');
      expect(_text(tester, 'House / street'), '');
      expect(
        find.textContaining('could not find: House / street, PIN code'),
        findsOneWidget,
      );
    });

    group('existing text is never overwritten silently', () {
      testWidgets('fields that conflict -> asks; Cancel changes nothing', (
        tester,
      ) async {
        await _open(tester, _FakeLocation(() async => _bhopal));
        await tester.enterText(_field('City'), 'Indore');
        await _tapDetect(tester);
        expect(find.text('Replace the address you entered?'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(_text(tester, 'City'), 'Indore');
        expect(_text(tester, 'House / street'), '');
        expect(find.textContaining('Location detected'), findsNothing);
      });
      testWidgets('Fill empty only keeps what was typed', (tester) async {
        await _open(tester, _FakeLocation(() async => _bhopal));
        await tester.enterText(_field('City'), 'Indore');
        await _tapDetect(tester);
        await tester.tap(find.text('Fill empty only'));
        await tester.pumpAndSettle();
        expect(_text(tester, 'City'), 'Indore');
        expect(_text(tester, 'State'), 'Madhya Pradesh');
        expect(_text(tester, 'PIN code'), '462011');
      });
      testWidgets('Replace overwrites', (tester) async {
        await _open(tester, _FakeLocation(() async => _bhopal));
        await tester.enterText(_field('City'), 'Indore');
        await _tapDetect(tester);
        await tester.tap(find.text('Replace'));
        await tester.pumpAndSettle();
        expect(_text(tester, 'City'), 'Bhopal');
      });
      testWidgets('no conflict (same value, or other fields) -> no dialog', (
        tester,
      ) async {
        await _open(tester, _FakeLocation(() async => _bhopal));
        await tester.enterText(_field('Recipient name'), 'Asha');
        await tester.enterText(_field('City'), 'Bhopal');
        await _tapDetect(tester);
        expect(find.text('Replace the address you entered?'), findsNothing);
        expect(_text(tester, 'Recipient name'), 'Asha');
        expect(_text(tester, 'PIN code'), '462011');
      });
    });

    group('failures show a clear message, a retry and manual entry', () {
      const cases = {
        LocationProblem.denied: 'Location permission was denied',
        LocationProblem.deniedForever: 'Location permission is blocked',
        LocationProblem.servicesOff: 'Location is turned off',
        LocationProblem.timeout: "We couldn't get a GPS fix",
        LocationProblem.lookupFailed: "couldn't turn it into an address",
      };
      for (final c in cases.entries) {
        testWidgets(c.key.name, (tester) async {
          var fail = true;
          final loc = _FakeLocation(
            () async => fail ? throw LocationFailure(c.key) : _bhopal,
          );
          await _open(tester, loc);
          await _tapDetect(tester);
          expect(find.textContaining(c.value), findsOneWidget);
          expect(find.text('Retry'), findsOneWidget);
          expect(find.text('Enter manually'), findsOneWidget);
          expect(_text(tester, 'City'), ''); // nothing was filled in
          fail = false;
          await tester.tap(find.text('Retry'));
          await tester.pumpAndSettle();
          expect(loc.detects, 2);
          expect(find.textContaining(c.value), findsNothing);
          expect(_text(tester, 'City'), 'Bhopal');
        });
      }

      testWidgets(
        'permanently denied offers the app settings; location off offers the location settings',
        (tester) async {
          final loc = _FakeLocation(
            () async =>
                throw const LocationFailure(LocationProblem.deniedForever),
          );
          await _open(tester, loc);
          await _tapDetect(tester);
          await tester.tap(find.text('Open settings'));
          expect(loc.appSettings, 1);
          loc.next = () async =>
              throw const LocationFailure(LocationProblem.servicesOff);
          await tester.tap(find.text('Retry'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Turn on location'));
          expect(loc.locationSettings, 1);
        },
      );

      testWidgets(
        'an unexpected error is handled like a lookup failure; Enter manually clears the banner',
        (tester) async {
          await _open(
            tester,
            _FakeLocation(() async => throw StateError('boom')),
          );
          await _tapDetect(tester);
          expect(
            find.textContaining("couldn't turn it into an address"),
            findsOneWidget,
          );
          await tester.tap(find.text('Enter manually'));
          await tester.pumpAndSettle();
          expect(
            find.textContaining("couldn't turn it into an address"),
            findsNothing,
          );
          await tester.enterText(_field('House / street'), 'Typed by hand');
          expect(_text(tester, 'House / street'), 'Typed by hand');
        },
      );
    });
  });

  group('sharing the map location with the seller', () {
    Future<void> fillAndSave(WidgetTester tester) async {
      await tester.enterText(_field('Recipient name'), 'Asha');
      await tester.enterText(_field('Mobile number'), '9876543210');
      await _scrollTo(tester, find.text('Save address'));
      await tester.tap(find.text('Save address'));
      await tester.pumpAndSettle();
    }

    testWidgets('a detected position is saved with the address by default', (
      tester,
    ) async {
      final http = await _open(tester, _FakeLocation(() async => _bhopalGps));
      expect(find.byKey(const Key('share-location')), findsNothing);
      await _tapDetect(tester);
      await _scrollTo(tester, find.byKey(const Key('share-location')));
      expect(
        tester
            .widget<SwitchListTile>(find.byKey(const Key('share-location')))
            .value,
        isTrue,
      );
      await fillAndSave(tester);
      final post =
          http.requests.firstWhere((r) => r.method == 'POST').data as Map;
      expect(post['latitude'], 23.233333);
      expect(post['longitude'], 77.433333);
    });

    testWidgets('switching sharing off saves only the written address', (
      tester,
    ) async {
      final http = await _open(tester, _FakeLocation(() async => _bhopalGps));
      await _tapDetect(tester);
      await _scrollTo(tester, find.byKey(const Key('share-location')));
      await tester.tap(find.byKey(const Key('share-location')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SwitchListTile>(find.byKey(const Key('share-location')))
            .value,
        isFalse,
      );
      await fillAndSave(tester);
      final post =
          http.requests.firstWhere((r) => r.method == 'POST').data as Map;
      expect(post.keys, isNot(contains('latitude')));
      expect(post.keys, isNot(contains('longitude')));
      expect(post, containsPair('city', 'Bhopal'));
    });

    testWidgets('typing an address by hand never attaches a position', (
      tester,
    ) async {
      final http = await _open(tester, _FakeLocation(() async => _bhopalGps));
      await tester.enterText(_field('House / street'), '5 Park Street');
      await tester.enterText(_field('City'), 'Indore');
      await tester.enterText(_field('State'), 'Madhya Pradesh');
      await tester.enterText(_field('PIN code'), '452001');
      expect(find.byKey(const Key('share-location')), findsNothing);
      await fillAndSave(tester);
      final post =
          http.requests.firstWhere((r) => r.method == 'POST').data as Map;
      expect(post.keys, isNot(contains('latitude')));
    });

    testWidgets(
      '"Fill empty only" mixes typed and detected text, so no position is attached',
      (tester) async {
        final http = await _open(tester, _FakeLocation(() async => _bhopalGps));
        await tester.enterText(_field('City'), 'Indore');
        await _tapDetect(tester);
        await tester.tap(find.text('Fill empty only'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('share-location')), findsNothing);
        await fillAndSave(tester);
        final post =
            http.requests.firstWhere((r) => r.method == 'POST').data as Map;
        expect(post.keys, isNot(contains('latitude')));
        expect(post, containsPair('city', 'Indore'));
      },
    );

    testWidgets('"Replace" keeps the position of the detected address', (
      tester,
    ) async {
      final http = await _open(tester, _FakeLocation(() async => _bhopalGps));
      await tester.enterText(_field('City'), 'Indore');
      await _tapDetect(tester);
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();
      await fillAndSave(tester);
      final post =
          http.requests.firstWhere((r) => r.method == 'POST').data as Map;
      expect(post['latitude'], 23.233333);
    });

    testWidgets('changing the city or PIN after detecting drops the position', (
      tester,
    ) async {
      final http = await _open(tester, _FakeLocation(() async => _bhopalGps));
      await _tapDetect(tester);
      await tester.enterText(_field('PIN code'), '452001');
      await tester.pumpAndSettle();
      await _scrollTo(tester, find.byKey(const Key('location-dropped')));
      expect(find.byKey(const Key('location-dropped')), findsOneWidget);
      expect(find.byKey(const Key('share-location')), findsNothing);
      await fillAndSave(tester);
      final post =
          http.requests.firstWhere((r) => r.method == 'POST').data as Map;
      expect(post.keys, isNot(contains('latitude')));
    });

    testWidgets('editing the street or area keeps the position', (
      tester,
    ) async {
      final http = await _open(tester, _FakeLocation(() async => _bhopalGps));
      await _tapDetect(tester);
      await tester.enterText(_field('House / street'), 'Flat 4B, MP Nagar');
      await fillAndSave(tester);
      final post =
          http.requests.firstWhere((r) => r.method == 'POST').data as Map;
      expect(post['latitude'], 23.233333);
    });

    Map<String, dynamic> existingAddress({double? lat, double? lng}) => {
      'id': 'a1',
      'address_type': 'both',
      'recipient_name': 'Asha',
      'phone': '9876543210',
      'address_line1': '12 MP Nagar Road',
      'city': 'Bhopal',
      'state': 'Madhya Pradesh',
      'postal_code': '462011',
      'country': 'India',
      'is_default': false,
      'latitude': lat,
      'longitude': lng,
    };

    testWidgets('editing an address that shares its position keeps it', (
      tester,
    ) async {
      final http = await _open(
        tester,
        _FakeLocation(() async => _bhopal),
        addressId: 'a1',
        existing: [existingAddress(lat: 23.233333, lng: 77.433333)],
      );
      await _scrollTo(tester, find.byKey(const Key('share-location')));
      expect(
        tester
            .widget<SwitchListTile>(find.byKey(const Key('share-location')))
            .value,
        isTrue,
      );
      await _scrollTo(tester, find.text('Save address'));
      await tester.tap(find.text('Save address'));
      await tester.pumpAndSettle();
      final put =
          http.requests.firstWhere((r) => r.method == 'PUT').data as Map;
      expect(put['latitude'], 23.233333);
      expect(put['longitude'], 77.433333);
    });

    testWidgets('turning sharing off while editing clears the position', (
      tester,
    ) async {
      final http = await _open(
        tester,
        _FakeLocation(() async => _bhopal),
        addressId: 'a1',
        existing: [existingAddress(lat: 23.233333, lng: 77.433333)],
      );
      await _scrollTo(tester, find.byKey(const Key('share-location')));
      await tester.tap(find.byKey(const Key('share-location')));
      await tester.pumpAndSettle();
      await _scrollTo(tester, find.text('Save address'));
      await tester.tap(find.text('Save address'));
      await tester.pumpAndSettle();
      final put =
          http.requests.firstWhere((r) => r.method == 'PUT').data as Map;
      expect(put, containsPair('latitude', null));
      expect(put, containsPair('longitude', null));
    });

    testWidgets(
      'editing an address without a position sends explicit nulls and shows no toggle',
      (tester) async {
        final http = await _open(
          tester,
          _FakeLocation(() async => _bhopal),
          addressId: 'a1',
          existing: [existingAddress()],
        );
        expect(find.byKey(const Key('share-location')), findsNothing);
        await tester.ensureVisible(find.text('Save address'));
        await tester.tap(find.text('Save address'));
        await tester.pumpAndSettle();
        final put =
            http.requests.firstWhere((r) => r.method == 'PUT').data as Map;
        expect(put, containsPair('latitude', null));
      },
    );
  });
}
