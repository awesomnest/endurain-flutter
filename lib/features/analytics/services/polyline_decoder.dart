import 'package:latlong2/latlong.dart';

/// Decodes a Google Encoded Polyline string (precision 1e5) into geographic
/// coordinates.
///
/// Returns an empty list for empty or truncated inputs instead of throwing, so
/// a single malformed track cannot break heatmap or segment rendering.
List<LatLng> decodePolyline(String encoded) {
  if (encoded.isEmpty) {
    return const <LatLng>[];
  }

  final points = <LatLng>[];
  final length = encoded.length;
  var index = 0;
  var lat = 0;
  var lon = 0;

  while (index < length) {
    final latDelta = _decodeNextDelta(encoded, index);
    if (latDelta == null) {
      break;
    }
    lat += latDelta.value;
    index = latDelta.nextIndex;

    if (index >= length) {
      break;
    }

    final lonDelta = _decodeNextDelta(encoded, index);
    if (lonDelta == null) {
      break;
    }
    lon += lonDelta.value;
    index = lonDelta.nextIndex;

    final latitude = lat / 1e5;
    final longitude = lon / 1e5;
    if (latitude >= -90.0 &&
        latitude <= 90.0 &&
        longitude >= -180.0 &&
        longitude <= 180.0) {
      points.add(LatLng(latitude, longitude));
    }
  }

  return points;
}

({int value, int nextIndex})? _decodeNextDelta(String encoded, int startIndex) {
  var index = startIndex;
  var shift = 0;
  var result = 0;

  while (index < encoded.length) {
    final byte = encoded.codeUnitAt(index++) - 63;
    if (byte < 0) {
      return null;
    }
    result |= (byte & 0x1F) << shift;
    shift += 5;
    if (byte < 0x20) {
      final delta = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      return (value: delta, nextIndex: index);
    }
  }

  return null;
}
