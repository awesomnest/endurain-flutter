import 'dart:convert';

import 'package:endurain/core/auth/auth_service.dart';
import 'package:endurain/core/auth/auth_session_store.dart';
import 'package:endurain/core/auth/secure_storage_service.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_client.dart';
import 'package:endurain/core/network/base_http_client.dart';
import 'package:endurain/core/services/platform/multipart_upload_adapter.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
  });

  test('attaches X-Device-Id from SecureStorageService automatically', () async {
    final storage = SecureStorageService();
    await AuthSessionStore(storage: storage).saveSession(
      origin: 'https://example.test',
      accessToken: 'tok-1',
      refreshToken: 'ref-1',
      sessionId: 'sid-1',
      accountId: 'user-1',
      expiresInSeconds: 3600,
    );
    await storage.setDeviceId('https://example.test', 'dev-abc-123');

    final requests = <http.Request>[];
    final client = ApiClient(
      storage: storage,
      authService: AuthService(storage: storage),
      baseClient: BaseHttpClient(
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response('{"items":[]}', 200);
        }),
      ),
    );

    await client.getJsonObject(
      '/api/v1/profile/devices',
      extraHeaders: {'X-Custom': 'yes'},
      failureCode: AppErrorCode.unexpectedResponseFormat,
    );

    expect(requests.single.headers['X-Device-Id'], 'dev-abc-123');
    expect(requests.single.headers['X-Custom'], 'yes');
  });

  test('postVoid handles 204 No Content with map body and null body', () async {
    final storage = SecureStorageService();
    await AuthSessionStore(storage: storage).saveSession(
      origin: 'https://example.test',
      accessToken: 'tok-1',
      refreshToken: 'ref-1',
      sessionId: 'sid-1',
      accountId: 'user-1',
      expiresInSeconds: 3600,
    );

    final requests = <http.Request>[];
    final client = ApiClient(
      storage: storage,
      authService: AuthService(storage: storage),
      baseClient: BaseHttpClient(
        httpClient: MockClient((request) async {
          requests.add(request);
          return http.Response('', 204);
        }),
      ),
    );

    await client.postVoid(
      '/api/v1/notifications/read',
      extraHeaders: {'X-Trace': '1'},
    );
    await client.postVoid(
      '/api/v1/profile/devices/delete-others',
      body: {'step_up': {'current_password': 'secret'}},
    );

    expect(requests, hasLength(2));
    expect(requests[0].method, 'POST');
    expect(requests[0].body, isEmpty);
    expect(requests[0].headers['X-Trace'], '1');
    expect(requests[1].method, 'POST');
    expect(requests[1].headers['Content-Type'], startsWith('application/json'));
    expect(jsonDecode(requests[1].body), {
      'step_up': {'current_password': 'secret'},
    });
  });

  test('uploadFile forwards PUT method, custom timeout, and device id', () async {
    final storage = SecureStorageService();
    await AuthSessionStore(storage: storage).saveSession(
      origin: 'https://example.test',
      accessToken: 'tok-1',
      refreshToken: 'ref-1',
      sessionId: 'sid-1',
      accountId: 'user-1',
      expiresInSeconds: 3600,
    );
    await storage.setDeviceId('https://example.test', 'dev-put-99');

    final adapter = _RecordingUploadAdapter();
    final client = ApiClient(
      storage: storage,
      authService: AuthService(storage: storage),
      uploadAdapter: adapter,
    );

    final response = await client.uploadFile(
      '/api/v1/profile/photo',
      '/tmp/avatar.jpg',
      'file',
      method: 'PUT',
      timeout: const Duration(seconds: 45),
    );

    expect(response.statusCode, 200);
    expect(adapter.lastMethod, 'PUT');
    expect(adapter.lastTimeout, const Duration(seconds: 45));
    expect(adapter.lastHeaders['X-Device-Id'], 'dev-put-99');
  });
}

class _RecordingUploadAdapter implements MultipartUploadAdapter {
  String? lastMethod;
  Duration? lastTimeout;
  Map<String, String> lastHeaders = const {};

  @override
  Future<http.StreamedResponse> uploadFile({
    required Uri url,
    required Map<String, String> headers,
    required String filePath,
    required String fieldName,
    String method = 'POST',
    Duration? timeout,
  }) async {
    lastMethod = method;
    lastTimeout = timeout;
    lastHeaders = headers;
    return http.StreamedResponse(const Stream<List<int>>.empty(), 200);
  }
}
