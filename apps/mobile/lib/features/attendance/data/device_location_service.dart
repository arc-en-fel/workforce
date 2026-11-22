import 'dart:async';
import 'package:geolocator/geolocator.dart';
import '../domain/location_service.dart';

class DeviceLocationService implements LocationService {
  @override
  Future<LocationFix> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationFailure(
        'Turn on device Location in Settings, then try again.',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationFailure(
        'Allow Location for Workforce in device Settings, then try again.',
      );
    }
    if (permission != LocationPermission.whileInUse &&
        permission != LocationPermission.always) {
      throw const LocationFailure(
        'Location permission was not granted. You can request an attendance correction instead.',
      );
    }
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 25),
        ),
      );
      if (!position.latitude.isFinite ||
          !position.longitude.isFinite ||
          !position.accuracy.isFinite) {
        throw const LocationFailure(
          'The device did not return a valid location. Try again outdoors.',
        );
      }
      return LocationFix(
        position.latitude,
        position.longitude,
        position.accuracy,
      );
    } on TimeoutException {
      throw const LocationFailure(
        'Location took too long. Move near an open area and try again.',
      );
    } on PermissionDeniedException {
      throw const LocationFailure(
        'Location permission changed. Allow Location in device Settings.',
      );
    } on LocationServiceDisabledException {
      throw const LocationFailure(
        'Device Location is off. Turn it on and try again.',
      );
    }
  }
}
