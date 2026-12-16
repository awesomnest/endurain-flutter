import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:endurain/features/updates/models/app_release_info.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Fetches release metadata from GitHub Releases and downloads verified APKs
/// into the app's temporary `updates/` directory.
class GitHubReleaseService {
  GitHubReleaseService({
    http.Client? httpClient,
    Future<Directory> Function()? tempDirectoryProvider,
    Uri? latestReleaseUri,
  }) : _httpClient = httpClient ?? http.Client(),
       _tempDirectoryProvider = tempDirectoryProvider ?? getTemporaryDirectory,
       _latestReleaseUri = latestReleaseUri ?? defaultLatestReleaseUri;

  static final Uri defaultLatestReleaseUri = Uri.parse(
    'https://api.github.com/repos/awesomnest/endurain-flutter/releases/latest',
  );

  static const String _phoneApkAssetName = 'app-release.apk';
  static const String _wearApkAssetName = 'wear-release.apk';
  static const String _updatesSubdir = 'updates';
  static const String _sha256Prefix = 'sha256:';

  final http.Client _httpClient;
  final Future<Directory> Function() _tempDirectoryProvider;
  final Uri _latestReleaseUri;

  /// Queries GitHub Releases for the latest published release.
  Future<AppReleaseInfo> fetchLatestRelease() async {
    final response = await _httpClient.get(
      _latestReleaseUri,
      headers: const {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'tadej-app',
      },
    );
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException(
        'Failed to check for updates (HTTP ${response.statusCode}).',
        uri: _latestReleaseUri,
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('Unexpected GitHub release response format.');
    }

    final tagName = (decoded['tag_name'] as String?)?.trim() ?? '';
    if (tagName.isEmpty) {
      throw const FormatException('Release response is missing tag_name.');
    }

    final rawTitle = (decoded['name'] as String?)?.trim();
    final title = (rawTitle != null && rawTitle.isNotEmpty)
        ? rawTitle
        : tagName;
    final releaseNotes = (decoded['body'] as String?) ?? '';
    final htmlUrl = (decoded['html_url'] as String?)?.trim() ?? '';

    String? phoneApkUrl;
    int? phoneApkSizeBytes;
    String? phoneApkSha256;
    String? wearApkUrl;
    int? wearApkSizeBytes;
    String? wearApkSha256;

    final assets = decoded['assets'];
    if (assets is List<Object?>) {
      for (final asset in assets) {
        if (asset is! Map<String, Object?>) {
          continue;
        }
        final name = asset['name'] as String?;
        final downloadUrl = (asset['browser_download_url'] as String?)?.trim();
        if (name == null || downloadUrl == null || downloadUrl.isEmpty) {
          continue;
        }
        if (name == _phoneApkAssetName) {
          phoneApkUrl = downloadUrl;
          final rawSize = asset['size'];
          phoneApkSizeBytes = rawSize is int ? rawSize : null;
          phoneApkSha256 = _parseSha256Digest(asset['digest'] as String?);
        } else if (name == _wearApkAssetName) {
          wearApkUrl = downloadUrl;
          final rawSize = asset['size'];
          wearApkSizeBytes = rawSize is int ? rawSize : null;
          wearApkSha256 = _parseSha256Digest(asset['digest'] as String?);
        }
      }
    }

    return AppReleaseInfo(
      tagName: tagName,
      title: title,
      releaseNotes: releaseNotes,
      htmlUrl: htmlUrl,
      phoneApkUrl: phoneApkUrl,
      phoneApkSizeBytes: phoneApkSizeBytes,
      phoneApkSha256: phoneApkSha256,
      wearApkUrl: wearApkUrl,
      wearApkSizeBytes: wearApkSizeBytes,
      wearApkSha256: wearApkSha256,
    );
  }

  /// Downloads the phone APK for [release] into `<tempDir>/updates/`, cleaning
  /// any older phone `.apk` files first and verifying SHA-256 when provided.
  Future<String> downloadApk(
    AppReleaseInfo release, {
    required void Function(double progress) onProgress,
  }) async {
    final downloadUrl = release.phoneApkUrl;
    if (downloadUrl == null || downloadUrl.isEmpty) {
      throw StateError('Release ${release.tagName} has no phone APK asset.');
    }
    return _downloadVerifiedApk(
      tagName: release.tagName,
      downloadUrl: downloadUrl,
      expectedSizeBytes: release.phoneApkSizeBytes,
      expectedSha256Hex: release.phoneApkSha256,
      filePrefix: 'tadej-',
      excludePrefix: 'tadej-wear-',
      onProgress: onProgress,
    );
  }

  /// Downloads `wear-release.apk` for [release] into `<tempDir>/updates/`,
  /// cleaning older cached Wear APKs and verifying SHA-256 when provided.
  Future<String> downloadWearApk(
    AppReleaseInfo release, {
    required void Function(double progress) onProgress,
  }) async {
    final downloadUrl = release.wearApkUrl;
    if (downloadUrl == null || downloadUrl.isEmpty) {
      throw StateError('Release ${release.tagName} has no Wear OS APK asset.');
    }
    return _downloadVerifiedApk(
      tagName: release.tagName,
      downloadUrl: downloadUrl,
      expectedSizeBytes: release.wearApkSizeBytes,
      expectedSha256Hex: release.wearApkSha256,
      filePrefix: 'tadej-wear-',
      onProgress: onProgress,
    );
  }

  Future<String> _downloadVerifiedApk({
    required String tagName,
    required String downloadUrl,
    required int? expectedSizeBytes,
    required String? expectedSha256Hex,
    required String filePrefix,
    String? excludePrefix,
    required void Function(double progress) onProgress,
  }) async {
    final uri = Uri.parse(downloadUrl);
    final tempDir = await _tempDirectoryProvider();
    final updatesDir = Directory(
      '${tempDir.path}${Platform.pathSeparator}$_updatesSubdir',
    );
    await updatesDir.create(recursive: true);
    await _cleanExistingApks(
      updatesDir,
      filePrefix: filePrefix,
      excludePrefix: excludePrefix,
    );

    final sanitizedTag = tagName.replaceAll(RegExp(r'[^0-9A-Za-z._-]'), '_');
    final destinationFile = File(
      '${updatesDir.path}${Platform.pathSeparator}$filePrefix$sanitizedTag.apk',
    );

    final request = http.Request('GET', uri)
      ..headers['User-Agent'] = 'tadej-app';
    final response = await _httpClient.send(request);
    if (response.statusCode != HttpStatus.ok) {
      await response.stream.drain<void>();
      throw HttpException(
        'Failed to download update (HTTP ${response.statusCode}).',
        uri: uri,
      );
    }

    final totalBytes =
        (response.contentLength != null && response.contentLength! > 0)
        ? response.contentLength!
        : (expectedSizeBytes ?? 0);

    final digestSink = _SingleDigestSink();
    final hashInput = sha256.startChunkedConversion(digestSink);
    final fileSink = destinationFile.openWrite();
    var receivedBytes = 0;

    try {
      await for (final chunk in response.stream) {
        fileSink.add(chunk);
        hashInput.add(chunk);
        receivedBytes += chunk.length;
        if (totalBytes > 0) {
          onProgress((receivedBytes / totalBytes).clamp(0.0, 1.0));
        }
      }
      hashInput.close();
      await fileSink.flush();
    } catch (_) {
      await fileSink.close();
      await _deleteIfPresent(destinationFile);
      rethrow;
    }
    await fileSink.close();

    final expectedSha256 = expectedSha256Hex?.toLowerCase();
    if (expectedSha256 != null && expectedSha256.isNotEmpty) {
      final actualSha256 = digestSink.digest?.toString().toLowerCase();
      if (actualSha256 != expectedSha256) {
        await _deleteIfPresent(destinationFile);
        throw const FormatException(
          'Downloaded APK failed SHA-256 verification and was removed.',
        );
      }
    }

    onProgress(1.0);
    return destinationFile.path;
  }

  Future<void> _cleanExistingApks(
    Directory updatesDir, {
    required String filePrefix,
    String? excludePrefix,
  }) async {
    await for (final entity in updatesDir.list()) {
      if (entity is! File) {
        continue;
      }
      final baseName = entity.uri.pathSegments.isEmpty
          ? ''
          : entity.uri.pathSegments.last;
      if (!baseName.toLowerCase().endsWith('.apk')) {
        continue;
      }
      if (!baseName.startsWith(filePrefix)) {
        continue;
      }
      if (excludePrefix != null && baseName.startsWith(excludePrefix)) {
        continue;
      }
      await _deleteIfPresent(entity);
    }
  }

  Future<void> _deleteIfPresent(File file) async {
    try {
      await file.delete();
    } on FileSystemException {
      // File was already removed or inaccessible.
    }
  }

  static String? _parseSha256Digest(String? rawDigest) {
    if (rawDigest == null) {
      return null;
    }
    final trimmed = rawDigest.trim();
    if (trimmed.toLowerCase().startsWith(_sha256Prefix)) {
      final hash = trimmed.substring(_sha256Prefix.length).trim().toLowerCase();
      return hash.isEmpty ? null : hash;
    }
    return null;
  }
}

class _SingleDigestSink implements Sink<Digest> {
  Digest? digest;

  @override
  void add(Digest data) {
    digest = data;
  }

  @override
  void close() {}
}
