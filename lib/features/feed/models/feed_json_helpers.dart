import 'package:latlong2/latlong.dart';

/// Shared null-safe JSON parsing helpers and Google polyline decoder for the
/// feed feature models.
String? readFeedString(Object? value) {
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  return null;
}

String? readFeedStringOrCode(Object? value) {
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  if (value is int) {
    return value.toString();
  }
  return null;
}

String? readFeedVisibility(Object? value) {
  if (value is String) {
    final trimmed = value.trim().toLowerCase();
    return trimmed.isEmpty ? null : trimmed;
  }
  return switch (value) {
    0 => 'public',
    1 => 'followers',
    2 => 'private',
    _ => null,
  };
}

bool readFeedBool(Object? value) => value is bool ? value : false;

int? readFeedInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num && value.isFinite) {
    return value.round();
  }
  if (value is String) {
    return int.tryParse(value.trim());
  }
  return null;
}

double? readFeedDouble(Object? value) {
  if (value is num && value.isFinite) {
    return value.toDouble();
  }
  if (value is String) {
    final parsed = double.tryParse(value.trim());
    return parsed != null && parsed.isFinite ? parsed : null;
  }
  return null;
}

DateTime? readFeedDateTime(Object? value) {
  if (value is String && value.trim().isNotEmpty) {
    return DateTime.tryParse(value.trim());
  }
  return null;
}

List<double> readFeedDoubleList(Object? value) {
  if (value is! List) {
    return const <double>[];
  }
  final result = <double>[];
  for (final item in value) {
    result.add(readFeedDouble(item) ?? 0.0);
  }
  return List<double>.unmodifiable(result);
}

String? nonEmptyTrimmed(String? value) {
  if (value == null) {
    return null;
  }
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// Decodes a Google-encoded polyline (precision 1e5) into [LatLng] points.
///
/// Malformed or truncated input stops decoding cleanly and returns all valid
/// points decoded so far.
List<LatLng> decodeGooglePolyline(String encoded) {
  if (encoded.isEmpty) {
    return const <LatLng>[];
  }

  final points = <LatLng>[];
  var index = 0;
  var lat = 0;
  var lng = 0;

  int? readDelta() {
    var result = 0;
    var shift = 0;
    while (index < encoded.length) {
      final byte = encoded.codeUnitAt(index++) - 63;
      if (byte < 0) {
        return null;
      }
      result |= (byte & 0x1f) << shift;
      shift += 5;
      if (byte < 0x20) {
        return (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      }
      if (shift > 35) {
        return null;
      }
    }
    return null;
  }

  while (index < encoded.length) {
    final dLat = readDelta();
    if (dLat == null) {
      break;
    }
    final dLng = readDelta();
    if (dLng == null) {
      break;
    }
    lat += dLat;
    lng += dLng;
    final latitude = lat / 1e5;
    final longitude = lng / 1e5;
    if (latitude >= -90 &&
        latitude <= 90 &&
        longitude >= -180 &&
        longitude <= 180) {
      points.add(LatLng(latitude, longitude));
    }
  }

  return List<LatLng>.unmodifiable(points);
}
