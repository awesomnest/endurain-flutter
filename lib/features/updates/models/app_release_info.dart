import 'package:flutter/foundation.dart';

/// Parsed semantic version with optional build number (e.g. `0.12.4+27`).
@immutable
class ParsedAppVersion implements Comparable<ParsedAppVersion> {
  const ParsedAppVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.buildNumber,
  });

  final int major;
  final int minor;
  final int patch;
  final int? buildNumber;

  @override
  int compareTo(ParsedAppVersion other) {
    final majorCmp = major.compareTo(other.major);
    if (majorCmp != 0) {
      return majorCmp;
    }
    final minorCmp = minor.compareTo(other.minor);
    if (minorCmp != 0) {
      return minorCmp;
    }
    final patchCmp = patch.compareTo(other.patch);
    if (patchCmp != 0) {
      return patchCmp;
    }
    return (buildNumber ?? 0).compareTo(other.buildNumber ?? 0);
  }

  @override
  bool operator ==(Object other) {
    return other is ParsedAppVersion &&
        other.major == major &&
        other.minor == minor &&
        other.patch == patch &&
        other.buildNumber == buildNumber;
  }

  @override
  int get hashCode => Object.hash(major, minor, patch, buildNumber);

  @override
  String toString() {
    final base = '$major.$minor.$patch';
    return buildNumber == null ? base : '$base+$buildNumber';
  }
}

/// Parses and compares app release tags (`v0.12.4+27`, `0.12.4+27`, `v1.2.0`).
abstract final class AppVersionComparator {
  static final RegExp _versionPattern = RegExp(
    r'^v?(\d+)\.(\d+)(?:\.(\d+))?(?:\+(\d+))?$',
    caseSensitive: false,
  );

  /// Parses [raw] into a [ParsedAppVersion], or returns `null` if invalid.
  static ParsedAppVersion? parse(String raw) {
    final match = _versionPattern.firstMatch(raw.trim());
    if (match == null) {
      return null;
    }
    final major = int.tryParse(match.group(1)!);
    final minor = int.tryParse(match.group(2)!);
    final patch = match.group(3) == null ? 0 : int.tryParse(match.group(3)!);
    final buildNumber = match.group(4) == null
        ? null
        : int.tryParse(match.group(4)!);
    if (major == null || minor == null || patch == null) {
      return null;
    }
    if (match.group(4) != null && buildNumber == null) {
      return null;
    }
    return ParsedAppVersion(
      major: major,
      minor: minor,
      patch: patch,
      buildNumber: buildNumber,
    );
  }

  /// Returns `true` when [candidateTag] is strictly newer than the installed
  /// [currentVersion] + [currentBuildNumber].
  static bool isNewer({
    required String candidateTag,
    required String currentVersion,
    required String currentBuildNumber,
  }) {
    final candidate = parse(candidateTag);
    if (candidate == null) {
      return false;
    }
    final trimmedVersion = currentVersion.trim();
    final trimmedBuild = currentBuildNumber.trim();
    final combinedCurrent = trimmedVersion.contains('+') || trimmedBuild.isEmpty
        ? trimmedVersion
        : '$trimmedVersion+$trimmedBuild';
    final current = parse(combinedCurrent);
    if (current == null) {
      return false;
    }
    return candidate.compareTo(current) > 0;
  }
}

/// Metadata for a GitHub Release published for tadej.
@immutable
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.tagName,
    required this.title,
    required this.releaseNotes,
    required this.htmlUrl,
    this.phoneApkUrl,
    this.phoneApkSizeBytes,
    this.phoneApkSha256,
    this.wearApkUrl,
    this.wearApkSizeBytes,
    this.wearApkSha256,
  });

  final String tagName;
  final String title;
  final String releaseNotes;
  final String htmlUrl;
  final String? phoneApkUrl;
  final int? phoneApkSizeBytes;
  final String? phoneApkSha256;
  final String? wearApkUrl;
  final int? wearApkSizeBytes;
  final String? wearApkSha256;
}
