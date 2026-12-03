import 'package:endurain/features/analytics/services/polyline_decoder.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('decodePolyline', () {
    test('returns empty list for empty string', () {
      expect(decodePolyline(''), isEmpty);
    });

    test('decodes Google standard reference polyline accurately', () {
      // Standard example from Google Encoded Polyline Algorithm Format docs:
      // (38.5, -120.2), (40.7, -120.95), (43.252, -126.453)
      final points = decodePolyline(r'_p~iF~ps|U_ulLnnqC_mqNvxq`@');

      expect(points, hasLength(3));
      expect(points[0].latitude, closeTo(38.5, 1e-5));
      expect(points[0].longitude, closeTo(-120.2, 1e-5));
      expect(points[1].latitude, closeTo(40.7, 1e-5));
      expect(points[1].longitude, closeTo(-120.95, 1e-5));
      expect(points[2].latitude, closeTo(43.252, 1e-5));
      expect(points[2].longitude, closeTo(-126.453, 1e-5));
    });

    test('decodes negative latitude and positive longitude deltas', () {
      // (0.0, 0.0) -> (-0.00010, 0.00010)
      final points = decodePolyline('??RS');
      expect(points, hasLength(2));
      expect(points[0].latitude, closeTo(0.0, 1e-5));
      expect(points[0].longitude, closeTo(0.0, 1e-5));
      expect(points[1].latitude, closeTo(-0.0001, 1e-5));
      expect(points[1].longitude, closeTo(0.0001, 1e-5));
    });

    test('stops gracefully on truncated input mid-latitude or missing lon', () {
      // Truncated continuation byte (0x20 bit set, never terminated)
      expect(decodePolyline('~'), isEmpty);
      // Single valid latitude delta with no longitude following
      expect(decodePolyline('?'), isEmpty);
      // Valid latitude followed by truncated longitude
      expect(decodePolyline('?~'), isEmpty);
    });

    test('stops gracefully on invalid ASCII byte below 63', () {
      expect(decodePolyline(' '), isEmpty);
      // Valid first point followed by invalid character
      final points = decodePolyline('?? ');
      expect(points, hasLength(1));
      expect(points.first.latitude, closeTo(0.0, 1e-5));
      expect(points.first.longitude, closeTo(0.0, 1e-5));
    });

    test('filters out coordinates outside valid lat/lon bounds', () {
      // Encode delta of +100.00000 deg (10_000_000 -> out of [-90, 90])
      final encodedInvalidLat = _encodeValue(10000000) + _encodeValue(0);
      expect(decodePolyline(encodedInvalidLat), isEmpty);
    });
  });
}

String _encodeValue(int value) {
  var v = value < 0 ? ~(value << 1) : (value << 1);
  final buffer = StringBuffer();
  while (v >= 0x20) {
    buffer.writeCharCode((0x20 | (v & 0x1F)) + 63);
    v >>= 5;
  }
  buffer.writeCharCode(v + 63);
  return buffer.toString();
}
