import 'package:endurain/features/updates/models/app_release_info.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppVersionComparator.parse', () {
    test('parses tag with leading v and build number', () {
      final parsed = AppVersionComparator.parse('v0.12.4+27');
      expect(
        parsed,
        const ParsedAppVersion(major: 0, minor: 12, patch: 4, buildNumber: 27),
      );
      expect(parsed.toString(), '0.12.4+27');
    });

    test('parses bare version with build number', () {
      final parsed = AppVersionComparator.parse('0.12.4+27');
      expect(
        parsed,
        const ParsedAppVersion(major: 0, minor: 12, patch: 4, buildNumber: 27),
      );
    });

    test('parses tag without build number and trims whitespace', () {
      final parsed = AppVersionComparator.parse('  V1.2.0  ');
      expect(parsed, const ParsedAppVersion(major: 1, minor: 2, patch: 0));
      expect(parsed.toString(), '1.2.0');
    });

    test('parses two-part version as patch 0', () {
      final parsed = AppVersionComparator.parse('v2.5');
      expect(parsed, const ParsedAppVersion(major: 2, minor: 5, patch: 0));
    });

    test('returns null for malformed tags', () {
      expect(AppVersionComparator.parse(''), isNull);
      expect(AppVersionComparator.parse('latest'), isNull);
      expect(AppVersionComparator.parse('v1'), isNull);
      expect(AppVersionComparator.parse('v1.2.3+abc'), isNull);
      expect(AppVersionComparator.parse('release-1.0.0'), isNull);
    });
  });

  group('AppVersionComparator.isNewer', () {
    test('detects newer major, minor, patch, and build versions', () {
      expect(
        AppVersionComparator.isNewer(
          candidateTag: 'v1.0.0+1',
          currentVersion: '0.12.4',
          currentBuildNumber: '27',
        ),
        isTrue,
      );
      expect(
        AppVersionComparator.isNewer(
          candidateTag: 'v0.13.0+28',
          currentVersion: '0.12.4',
          currentBuildNumber: '27',
        ),
        isTrue,
      );
      expect(
        AppVersionComparator.isNewer(
          candidateTag: 'v0.12.5',
          currentVersion: '0.12.4',
          currentBuildNumber: '27',
        ),
        isTrue,
      );
      expect(
        AppVersionComparator.isNewer(
          candidateTag: 'v0.12.4+28',
          currentVersion: '0.12.4',
          currentBuildNumber: '27',
        ),
        isTrue,
      );
    });

    test('returns false when equal or older', () {
      expect(
        AppVersionComparator.isNewer(
          candidateTag: 'v0.12.4+27',
          currentVersion: '0.12.4',
          currentBuildNumber: '27',
        ),
        isFalse,
      );
      expect(
        AppVersionComparator.isNewer(
          candidateTag: 'v0.12.4',
          currentVersion: '0.12.4',
          currentBuildNumber: '27',
        ),
        isFalse,
      );
      expect(
        AppVersionComparator.isNewer(
          candidateTag: 'v0.12.4+26',
          currentVersion: '0.12.4',
          currentBuildNumber: '27',
        ),
        isFalse,
      );
      expect(
        AppVersionComparator.isNewer(
          candidateTag: 'v0.12.3+99',
          currentVersion: '0.12.4',
          currentBuildNumber: '27',
        ),
        isFalse,
      );
    });

    test('handles currentVersion that already embeds +buildNumber', () {
      expect(
        AppVersionComparator.isNewer(
          candidateTag: 'v0.12.4+28',
          currentVersion: '0.12.4+27',
          currentBuildNumber: '27',
        ),
        isTrue,
      );
      expect(
        AppVersionComparator.isNewer(
          candidateTag: 'v0.12.4+27',
          currentVersion: '0.12.4+27',
          currentBuildNumber: '',
        ),
        isFalse,
      );
    });

    test(
      'returns false when candidate or current version cannot be parsed',
      () {
        expect(
          AppVersionComparator.isNewer(
            candidateTag: 'nightly',
            currentVersion: '0.12.4',
            currentBuildNumber: '27',
          ),
          isFalse,
        );
        expect(
          AppVersionComparator.isNewer(
            candidateTag: 'v0.12.5',
            currentVersion: 'invalid',
            currentBuildNumber: '27',
          ),
          isFalse,
        );
      },
    );
  });
}
