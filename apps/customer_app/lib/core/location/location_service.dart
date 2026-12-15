import 'dart:async';

import 'package:geocoding/geocoding.dart' as geo;
import 'package:geolocator/geolocator.dart';

/// The address fields a GPS fix could be turned into. Any of them can be empty; the user reviews and edits everything before saving.
class DetectedAddress {
  const DetectedAddress({
    this.line1 = '',
    this.line2 = '',
    this.city = '',
    this.state = '',
    this.postalCode = '',
    this.latitude,
    this.longitude,
  });
  final String line1, line2, city, state, postalCode;

  /// The GPS fix the address was looked up from (null when unknown).
  final double? latitude, longitude;
  DetectedAddress withPosition(double lat, double lng) => DetectedAddress(
    line1: line1,
    line2: line2,
    city: city,
    state: state,
    postalCode: postalCode,
    latitude: lat,
    longitude: lng,
  );

  bool get isEmpty =>
      line1.isEmpty &&
      line2.isEmpty &&
      city.isEmpty &&
      state.isEmpty &&
      postalCode.isEmpty;
}

enum LocationProblem {
  /// The phone's location switch (GPS) is off.
  servicesOff,

  /// The user said no (can be asked again).
  denied,

  /// "Don't ask again" / blocked: only the system settings can change it.
  deniedForever,

  /// No GPS fix in time.
  timeout,

  /// A fix was found but no address could be looked up for it (no network, no geocoder on the device, or nothing there).
  lookupFailed,
}

class LocationFailure implements Exception {
  const LocationFailure(this.problem);
  final LocationProblem problem;

  String get message => switch (problem) {
    LocationProblem.servicesOff =>
      'Location is turned off on your phone. Turn it on and try again.',
    LocationProblem.denied =>
      'Location permission was denied. Allow it to fill in your address, or enter it manually.',
    LocationProblem.deniedForever =>
      'Location permission is blocked. Enable it in the app settings, or enter the address manually.',
    LocationProblem.timeout =>
      "We couldn't get a GPS fix. Move to an open area and try again.",
    LocationProblem.lookupFailed =>
      "We found your position but couldn't turn it into an address. Try again, or enter it manually.",
  };
}

/// Current position -> address. Free, on-device services only (no Google Maps SDK, no paid API).
abstract class LocationService {
  /// Asks for permission (foreground only), reads one GPS fix and reverse-geocodes it. Throws [LocationFailure].
  Future<DetectedAddress> detectAddress();
  Future<void> openAppSettings();
  Future<void> openLocationSettings();
}

class DeviceLocationService implements LocationService {
  const DeviceLocationService();

  @override
  Future<DetectedAddress> detectAddress() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationFailure(LocationProblem.servicesOff);
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationFailure(LocationProblem.deniedForever);
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.unableToDetermine) {
      throw const LocationFailure(LocationProblem.denied);
    }

    final Position pos;
    try {
      pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
    } on TimeoutException {
      throw const LocationFailure(LocationProblem.timeout);
    } on LocationServiceDisabledException {
      throw const LocationFailure(LocationProblem.servicesOff);
    } on PermissionDeniedException {
      throw const LocationFailure(LocationProblem.denied);
    }

    try {
      final marks = await geo.Geocoding()
          .placemarkFromCoordinates(pos.latitude, pos.longitude)
          .timeout(const Duration(seconds: 15));
      final detected = addressFromPlacemarks(
        marks
            .map(
              (m) => PlacemarkParts(
                name: m.name,
                street: m.street,
                subLocality: m.subLocality,
                locality: m.locality,
                subAdministrativeArea: m.subAdministrativeArea,
                administrativeArea: m.administrativeArea,
                postalCode: m.postalCode,
              ),
            )
            .toList(),
      );
      if (detected.isEmpty) {
        throw const LocationFailure(LocationProblem.lookupFailed);
      }
      return detected.withPosition(pos.latitude, pos.longitude);
    } on LocationFailure {
      rethrow;
    } catch (_) {
      // no network, no geocoder on this device, timeout...
      throw const LocationFailure(LocationProblem.lookupFailed);
    }
  }

  @override
  Future<void> openAppSettings() async {
    await Geolocator.openAppSettings();
  }

  @override
  Future<void> openLocationSettings() async {
    await Geolocator.openLocationSettings();
  }
}

/// Plain copy of the Placemark fields we use (keeps the mapping testable without the plugin).
class PlacemarkParts {
  const PlacemarkParts({
    this.name,
    this.street,
    this.subLocality,
    this.locality,
    this.subAdministrativeArea,
    this.administrativeArea,
    this.postalCode,
  });
  final String? name,
      street,
      subLocality,
      locality,
      subAdministrativeArea,
      administrativeArea,
      postalCode;
}

final _plusCode = RegExp(r'^[A-Z0-9]{4,8}\+[A-Z0-9]{2,}', caseSensitive: false);
final _pin = RegExp(r'^[1-9][0-9]{5}$');

String _clean(String? s) {
  final t = (s ?? '').trim();
  return _plusCode.hasMatch(t)
      ? ''
      : t; // "7JMF+9X" style plus codes are not addresses
}

/// Picks the most useful placemark and maps it onto the form fields.
DetectedAddress addressFromPlacemarks(List<PlacemarkParts> marks) {
  DetectedAddress best = const DetectedAddress();
  var bestScore = -1;
  for (final m in marks) {
    final street = _clean(m.street);
    final name = _clean(m.name);
    final locality = _clean(m.locality);
    final city = locality.isNotEmpty
        ? locality
        : _clean(m.subAdministrativeArea);
    final pin = (m.postalCode ?? '').trim();
    var line1 = street.isNotEmpty ? street : name;
    final sub = _clean(m.subLocality);
    if (line1 == city || line1 == sub) {
      line1 = ''; // do not repeat the area as the street
    }
    final d = DetectedAddress(
      line1: line1,
      line2: sub,
      city: city,
      state: _clean(m.administrativeArea),
      postalCode: _pin.hasMatch(pin) ? pin : '',
    );
    final score = [
      d.line1,
      d.line2,
      d.city,
      d.state,
      d.postalCode,
    ].where((e) => e.isNotEmpty).length;
    if (score > bestScore) {
      best = d;
      bestScore = score;
    }
  }
  return best;
}
