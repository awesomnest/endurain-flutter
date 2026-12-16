import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:endurain/features/updates/models/app_release_info.dart';
import 'package:endurain/features/updates/services/github_release_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('GitHubReleaseService.fetchLatestRelease', () {
    test('parses phone APK, digest, Wear APK, and release metadata', () async {
      final payload = <String, Object?>{
        'tag_name': 'v0.13.0+28',
        'name': 'tadej 0.13.0',
        'body': '## Highlights\n- Faster sync\n- Bug fixes',
        'html_url': 'https://github.com/awesomnest/endurain-flutter/releases/tag/v0.13.0+28',
        'published_at': '2026-12-07T12:00:00Z',
        'assets': <Map<String, Object?>>[
          {
            'name': 'app-release.apk',
            'browser_download_url': 'https://github.com/awesomnest/endurain-flutter/releases/download/v0.13.0+28/app-release.apk',
            'size': 25165824,
            'digest': 'sha256:ABCDEF0123456789',
          },
          {
            'name': 'wear-release.apk',
            'browser_download_url': 'https://github.com/awesomnest/endurain-flutter/releases/download/v0.13.0+28/wear-release.apk',
            'size': 8388608,
            'digest': 'sha256:FEDCBA9876543210',
          },
        ],
      };

      final client = MockClient((request) async {
        expect(request.url, GitHubReleaseService.defaultLatestReleaseUri);
        expect(request.headers['Accept'], 'application/vnd.github+json');
        return http.Response(jsonEncode(payload), HttpStatus.ok);
      });

      final service = GitHubReleaseService(httpClient: client);
      final release = await service.fetchLatestRelease();

      expect(release.tagName, 'v0.13.0+28');
      expect(release.title, 'tadej 0.13.0');
      expect(release.releaseNotes, contains('Faster sync'));
      expect(
        release.phoneApkUrl,
        'https://github.com/awesomnest/endurain-flutter/releases/download/v0.13.0+28/app-release.apk',
      );
      expect(release.phoneApkSizeBytes, 25165824);
      expect(release.phoneApkSha256, 'abcdef0123456789');
      expect(
        release.wearApkUrl,
        'https://github.com/awesomnest/endurain-flutter/releases/download/v0.13.0+28/wear-release.apk',
      );
      expect(release.wearApkSizeBytes, 8388608);
      expect(release.wearApkSha256, 'fedcba9876543210');
    });

    test('throws HttpException on non-200 status', () async {
      final client = MockClient(
        (_) async => http.Response('rate limited', HttpStatus.forbidden),
      );
      final service = GitHubReleaseService(httpClient: client);

      await expectLater(
        service.fetchLatestRelease(),
        throwsA(isA<HttpException>()),
      );
    });

    test('throws FormatException when tag_name is missing', () async {
      final client = MockClient(
        (_) async => http.Response(jsonEncode({'name': 'x'}), HttpStatus.ok),
      );
      final service = GitHubReleaseService(httpClient: client);

      await expectLater(
        service.fetchLatestRelease(),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('GitHubReleaseService.downloadApk', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('tadej_updates_test_');
    });

    tearDown(() async {
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('streams APK, cleans old APKs, reports progress, and verifies SHA-256', () async {
      final updatesDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}updates',
      );
      await updatesDir.create(recursive: true);
      final staleApk = File(
        '${updatesDir.path}${Platform.pathSeparator}tadej-v0.12.0.apk',
      );
      await staleApk.writeAsBytes(const [1, 2, 3]);

      final apkBytes = utf8.encode('fake-apk-binary-payload-for-sha256-test');
      final expectedHash = sha256.convert(apkBytes).toString();
      final chunks = <List<int>>[
        apkBytes.sublist(0, 10),
        apkBytes.sublist(10, 24),
        apkBytes.sublist(24),
      ];

      final client = MockClient.streaming((request, bodyStream) async {
        return http.StreamedResponse(
          Stream<List<int>>.fromIterable(chunks),
          HttpStatus.ok,
          contentLength: apkBytes.length,
        );
      });

      final service = GitHubReleaseService(
        httpClient: client,
        tempDirectoryProvider: () async => tempDir,
      );

      final progressEvents = <double>[];
      final downloadedPath = await service.downloadApk(
        AppReleaseInfo(
          tagName: 'v0.13.0+28',
          title: 'v0.13.0+28',
          releaseNotes: '',
          htmlUrl: '',
          phoneApkUrl: 'https://example.com/app-release.apk',
          phoneApkSizeBytes: apkBytes.length,
          phoneApkSha256: expectedHash,
        ),
        onProgress: progressEvents.add,
      );

      expect(staleApk.existsSync(), isFalse);
      expect(
        downloadedPath,
        endsWith(
          '${Platform.pathSeparator}updates${Platform.pathSeparator}tadej-v0.13.0_28.apk',
        ),
      );
      final savedFile = File(downloadedPath);
      expect(savedFile.existsSync(), isTrue);
      expect(await savedFile.readAsBytes(), apkBytes);
      expect(progressEvents, isNotEmpty);
      expect(progressEvents.first, greaterThan(0.0));
      expect(progressEvents.last, 1.0);
    });

    test(
      'deletes downloaded file and throws FormatException on SHA-256 mismatch',
      () async {
        final apkBytes = utf8.encode('corrupted-apk-bytes');
        final client = MockClient.streaming((request, bodyStream) async {
          return http.StreamedResponse(
            Stream<List<int>>.value(apkBytes),
            HttpStatus.ok,
            contentLength: apkBytes.length,
          );
        });

        final service = GitHubReleaseService(
          httpClient: client,
          tempDirectoryProvider: () async => tempDir,
        );

        await expectLater(
          service.downloadApk(
            const AppReleaseInfo(
              tagName: 'v0.13.0+28',
              title: 'v0.13.0+28',
              releaseNotes: '',
              htmlUrl: '',
              phoneApkUrl: 'https://example.com/app-release.apk',
              phoneApkSha256: '0000000000000000000000000000000000000000000000000000000000000000',
            ),
            onProgress: (_) {},
          ),
          throwsA(isA<FormatException>()),
        );

        final expectedFile = File(
          '${tempDir.path}${Platform.pathSeparator}updates'
          '${Platform.pathSeparator}tadej-v0.13.0_28.apk',
        );
        expect(expectedFile.existsSync(), isFalse);
      },
    );

    test('succeeds when release has no SHA-256 digest', () async {
      final apkBytes = utf8.encode('unsigned-digest-apk');
      final client = MockClient.streaming((request, bodyStream) async {
        return http.StreamedResponse(
          Stream<List<int>>.value(apkBytes),
          HttpStatus.ok,
          contentLength: apkBytes.length,
        );
      });

      final service = GitHubReleaseService(
        httpClient: client,
        tempDirectoryProvider: () async => tempDir,
      );

      final path = await service.downloadApk(
        const AppReleaseInfo(
          tagName: 'v0.13.0',
          title: 'v0.13.0',
          releaseNotes: '',
          htmlUrl: '',
          phoneApkUrl: 'https://example.com/app-release.apk',
        ),
        onProgress: (_) {},
      );

      expect(File(path).existsSync(), isTrue);
    });

    test('downloadWearApk cleans old wear APKs without deleting phone APK', () async {
      final updatesDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}updates',
      );
      await updatesDir.create(recursive: true);
      final phoneApk = File(
        '${updatesDir.path}${Platform.pathSeparator}tadej-v0.13.0_28.apk',
      );
      final oldWearApk = File(
        '${updatesDir.path}${Platform.pathSeparator}tadej-wear-v0.12.7_32.apk',
      );
      await phoneApk.writeAsBytes(const [10, 20]);
      await oldWearApk.writeAsBytes(const [30, 40]);

      final wearBytes = utf8.encode('verified-wear-apk-bytes');
      final wearSha = sha256.convert(wearBytes).toString();
      final client = MockClient.streaming((request, bodyStream) async {
        return http.StreamedResponse(
          Stream<List<int>>.value(wearBytes),
          HttpStatus.ok,
          contentLength: wearBytes.length,
        );
      });

      final service = GitHubReleaseService(
        httpClient: client,
        tempDirectoryProvider: () async => tempDir,
      );

      final path = await service.downloadWearApk(
        AppReleaseInfo(
          tagName: 'v0.13.0+28',
          title: 'v0.13.0+28',
          releaseNotes: '',
          htmlUrl: '',
          wearApkUrl: 'https://example.com/wear-release.apk',
          wearApkSizeBytes: wearBytes.length,
          wearApkSha256: wearSha,
        ),
        onProgress: (_) {},
      );

      expect(phoneApk.existsSync(), isTrue);
      expect(oldWearApk.existsSync(), isFalse);
      expect(
        path,
        endsWith(
          '${Platform.pathSeparator}updates${Platform.pathSeparator}tadej-wear-v0.13.0_28.apk',
        ),
      );
      expect(await File(path).readAsBytes(), wearBytes);
    });
  });
}
