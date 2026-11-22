class LocationFix {
  const LocationFix(this.latitude, this.longitude, this.accuracy);
  final double latitude, longitude, accuracy;
}

class LocationFailure implements Exception {
  const LocationFailure(this.message);
  final String message;
}

abstract class LocationService {
  Future<LocationFix> current();
}
