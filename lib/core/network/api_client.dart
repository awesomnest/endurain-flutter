import 'dart:async';
import 'dart:convert';

import 'package:endurain/core/auth/auth_service.dart';
import 'package:endurain/core/auth/auth_session_store.dart';
import 'package:endurain/core/auth/secure_storage_service.dart';
import 'package:endurain/core/config/app_config.dart';
import 'package:endurain/core/constants/api_constants.dart';
import 'package:endurain/core/diagnostics/diagnostics_service.dart';
import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/core/network/api_response.dart';
import 'package:endurain/core/network/api_session_authorizer.dart';
import 'package:endurain/core/network/base_http_client.dart';
import 'package:endurain/core/network/http_diagnostics.dart';
import 'package:endurain/core/services/platform/multipart_upload_adapter.dart';
import 'package:endurain/core/utils/server_url_resolver.dart';
import 'package:http/http.dart' as http;

/// Authenticated API surface for the Endurain server.
///
/// Wraps an unauthenticated [BaseHttpClient] with the bearer-token concerns:
/// it resolves the active session's server origin, attaches a valid access
/// token, proactively refreshes a token that is about to expire, and
/// transparently refreshes-and-retries once on a `401`. Every request is scoped
/// to the expected connection profile so a response can never be applied to the
/// wrong account after a session change.
///
/// Two request families share this machinery:
/// - authenticated JSON verbs ([getJsonObject], [getJson], [postJsonObject],
///   [putJsonObject], [patchJsonObject], [delete]) for server endpoints, and
/// - multipart [uploadFile] for activity GPX and media uploads.
///
/// The unauthenticated auth/SSO/server-settings calls that first establish a
/// session use [BaseHttpClient] directly instead.
class ApiClient {
  ApiClient({
    SecureStorageService? storage,
    AuthSessionStore? sessionStore,
    AuthService? authService,
    BaseHttpClient? baseClient,
    MultipartUploadAdapter? uploadAdapter,
    Duration? uploadTimeout,
    AppConfig config = AppConfig.defaults,
    DiagnosticsRecorder? diagnostics,
  }) : _diagnostics = diagnostics ?? const NoopDiagnosticsRecorder() {
    final resolvedStorage = storage ?? SecureStorageService();
    final resolvedStore =
        sessionStore ??
        AuthSessionStore(storage: resolvedStorage, config: config);
    final resolvedAuthService =
        authService ??
        AuthService(sessionStore: resolvedStore, storage: storage);
    _storage = resolvedStorage;
    _authorizer = ApiSessionAuthorizer(
      sessionStore: resolvedStore,
      authService: resolvedAuthService,
      config: config,
    );
    _baseClient = baseClient ?? BaseHttpClient(diagnostics: _diagnostics);
    _uploadTimeout = uploadTimeout ?? ApiConstants.defaultUploadTimeout;
    _uploadAdapter = uploadAdapter ?? HttpMultipartUploadAdapter();
    _config = config;
  }

  late final SecureStorageService _storage;
  late final ApiSessionAuthorizer _authorizer;
  late final BaseHttpClient _baseClient;
  late final MultipartUploadAdapter _uploadAdapter;
  late final Duration _uploadTimeout;
  late final AppConfig _config;
  final DiagnosticsRecorder _diagnostics;

  /// Upload a file with multipart/form-data.
  Future<http.StreamedResponse> uploadFile(
    String endpoint,
    String filePath,
    String fieldName, {
    String method = 'POST',
    Duration? timeout,
    String? idempotencyKey,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    final stopwatch = Stopwatch()..start();
    final url = Uri.parse(endpoint);
    try {
      final response = await _uploadFile(
        endpoint,
        filePath,
        fieldName,
        method: method,
        timeout: timeout,
        idempotencyKey: idempotencyKey,
        expectedOrigin: expectedOrigin,
        expectedProfileId: expectedProfileId,
      );
      if (response.statusCode >= 400) {
        recordHttpFailure(
          _diagnostics,
          method: method,
          url: url,
          elapsed: stopwatch.elapsed,
          status: response.statusCode,
        );
      }
      return response;
    } catch (error) {
      recordHttpFailure(
        _diagnostics,
        method: method,
        url: url,
        elapsed: stopwatch.elapsed,
        error: error,
      );
      rethrow;
    }
  }

  Future<http.StreamedResponse> _uploadFile(
    String endpoint,
    String filePath,
    String fieldName, {
    String method = 'POST',
    Duration? timeout,
    String? idempotencyKey,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    final session = await _authorizer.getValidSession(
      expectedOrigin: expectedOrigin,
      expectedProfileId: expectedProfileId,
    );
    final serverUrl = ServerUrlResolver.normalize(
      session.origin,
      config: _config,
    );
    final deviceId = await _readDeviceId(serverUrl);
    final effectiveTimeout = timeout ?? _uploadTimeout;

    final url = Uri.parse('$serverUrl$endpoint');
    final headers = {
      ApiConstants.authorizationHeader: 'Bearer ${session.accessToken}',
      ApiConstants.clientTypeHeader: ApiConstants.clientTypeValue,
      ApiConstants.deviceIdHeader: ?deviceId,
      if (idempotencyKey != null && idempotencyKey.isNotEmpty)
        ApiConstants.idempotencyKeyHeader: idempotencyKey,
    };

    Future<http.StreamedResponse> upload() async {
      try {
        return await _uploadAdapter
            .uploadFile(
              url: url,
              headers: headers,
              filePath: filePath,
              fieldName: fieldName,
              method: method,
              timeout: effectiveTimeout,
            )
            .timeout(effectiveTimeout);
      } on TimeoutException {
        throw const AppException(AppErrorCode.requestTimeout);
      }
    }

    http.StreamedResponse response = await upload();

    if (response.statusCode == 401) {
      await response.stream.drain<void>();
      final refreshedSession = await _authorizer.refreshSessionAfter401(
        serverUrl: serverUrl,
        expectedOrigin: expectedOrigin,
        expectedProfileId: expectedProfileId,
      );
      headers[ApiConstants.authorizationHeader] =
          'Bearer ${refreshedSession.accessToken}';
      response = await upload();
    }

    return response;
  }

  // ── Authenticated JSON verbs ─────────────────────────────────────────────

  /// Sends an authenticated `GET` and returns the decoded JSON object.
  Future<Map<String, dynamic>> getJsonObject(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    return _sendAndDecode(
      'GET',
      endpoint,
      extraHeaders: extraHeaders,
      failureCode: failureCode,
      decode: ApiResponse.decodeJsonObject,
      expectedOrigin: expectedOrigin,
      expectedProfileId: expectedProfileId,
    );
  }

  /// Sends an authenticated `GET` and returns the decoded JSON object with the
  /// response headers (lower-cased names).
  Future<({Map<String, dynamic> body, Map<String, String> headers})>
  getJsonObjectWithHeaders(
    String endpoint, {
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    return _sendAndDecode(
      'GET',
      endpoint,
      failureCode: failureCode,
      decode: (response) => (
        body: ApiResponse.decodeJsonObject(response),
        headers: response.headers,
      ),
      expectedOrigin: expectedOrigin,
      expectedProfileId: expectedProfileId,
    );
  }

  /// Sends an authenticated `GET` and returns the decoded JSON value (object or
  /// list).
  Future<Object?> getJson(
    String endpoint, {
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    return _sendAndDecode(
      'GET',
      endpoint,
      failureCode: failureCode,
      decode: ApiResponse.decodeJson,
      expectedOrigin: expectedOrigin,
      expectedProfileId: expectedProfileId,
    );
  }

  /// Sends an authenticated `POST` with an optional JSON [body] and returns the
  /// decoded JSON object.
  Future<Map<String, dynamic>> postJsonObject(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) => _sendJsonForObject(
    'POST',
    endpoint,
    body: body,
    extraHeaders: extraHeaders,
    failureCode: failureCode,
    expectedOrigin: expectedOrigin,
    expectedProfileId: expectedProfileId,
  );

  /// Sends an authenticated `POST` expecting an empty or ignored `2xx` body
  /// (such as `204 No Content`).
  Future<void> postVoid(
    String endpoint, {
    Object? body,
    Map<String, String>? extraHeaders,
    AppErrorCode failureCode = AppErrorCode.unexpectedResponseFormat,
    String? expectedOrigin,
    String? expectedProfileId,
  }) {
    final isJsonPayload = body is Map || body is List;
    final encodedBody = isJsonPayload ? jsonEncode(body) : body;
    final mergedHeaders = isJsonPayload
        ? {
            ApiConstants.contentTypeHeader: ApiConstants.contentTypeJson,
            ...?extraHeaders,
          }
        : extraHeaders;
    return _sendAndDecode<void>(
      'POST',
      endpoint,
      body: encodedBody,
      extraHeaders: mergedHeaders,
      failureCode: failureCode,
      decode: (_) {},
      expectedOrigin: expectedOrigin,
      expectedProfileId: expectedProfileId,
    );
  }

  /// Sends an authenticated `PUT` with a JSON [body] and optional
  /// [extraHeaders] (such as `If-Match`) and returns the decoded JSON object.
  Future<Map<String, dynamic>> putJsonObject(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) => _sendJsonForObject(
    'PUT',
    endpoint,
    body: body,
    extraHeaders: extraHeaders,
    failureCode: failureCode,
    expectedOrigin: expectedOrigin,
    expectedProfileId: expectedProfileId,
  );

  /// Sends an authenticated `PATCH` with a JSON [body] and optional
  /// [extraHeaders] (such as `If-Match`) and returns the decoded JSON object.
  Future<Map<String, dynamic>> patchJsonObject(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) => _sendJsonForObject(
    'PATCH',
    endpoint,
    body: body,
    extraHeaders: extraHeaders,
    failureCode: failureCode,
    expectedOrigin: expectedOrigin,
    expectedProfileId: expectedProfileId,
  );

  /// Sends an authenticated `DELETE` and verifies a `2xx` status (e.g. `204`).
  Future<void> delete(
    String endpoint, {
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) => _sendAndDecode<void>(
    'DELETE',
    endpoint,
    extraHeaders: extraHeaders,
    failureCode: failureCode,
    decode: (_) {},
    expectedOrigin: expectedOrigin,
    expectedProfileId: expectedProfileId,
  );

  Future<Map<String, dynamic>> _sendJsonForObject(
    String method,
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    final mergedHeaders = body == null
        ? extraHeaders
        : {
            ApiConstants.contentTypeHeader: ApiConstants.contentTypeJson,
            ...?extraHeaders,
          };
    return _sendAndDecode(
      method,
      endpoint,
      body: body == null ? null : jsonEncode(body),
      extraHeaders: mergedHeaders,
      failureCode: failureCode,
      decode: ApiResponse.decodeJsonObject,
      expectedOrigin: expectedOrigin,
      expectedProfileId: expectedProfileId,
    );
  }

  Future<T> _sendAndDecode<T>(
    String method,
    String endpoint, {
    Object? body,
    Map<String, String>? extraHeaders,
    required AppErrorCode failureCode,
    required T Function(http.Response response) decode,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    final response = await _sendAuthorized(
      method,
      endpoint,
      body: body,
      extraHeaders: extraHeaders,
      expectedOrigin: expectedOrigin,
      expectedProfileId: expectedProfileId,
    );
    return ApiResponse.decodeOk(response, failureCode, decode);
  }

  Future<http.Response> _sendAuthorized(
    String method,
    String endpoint, {
    Object? body,
    Map<String, String>? extraHeaders,
    String? expectedOrigin,
    String? expectedProfileId,
  }) async {
    final session = await _authorizer.getValidSession(
      expectedOrigin: expectedOrigin,
      expectedProfileId: expectedProfileId,
    );
    final serverUrl = ServerUrlResolver.normalize(
      session.origin,
      config: _config,
    );
    final deviceId = await _readDeviceId(serverUrl);
    final url = Uri.parse('$serverUrl$endpoint');

    var response = await _baseClient.send(
      method,
      url,
      extraHeaders: _authHeaders(
        session.accessToken,
        deviceId: deviceId,
        extra: extraHeaders,
      ),
      body: body,
    );
    if (response.statusCode != 401) {
      return response;
    }

    final refreshed = await _authorizer.refreshSessionAfter401(
      serverUrl: serverUrl,
      expectedOrigin: expectedOrigin,
      expectedProfileId: expectedProfileId,
    );
    response = await _baseClient.send(
      method,
      url,
      extraHeaders: _authHeaders(
        refreshed.accessToken,
        deviceId: deviceId,
        extra: extraHeaders,
      ),
      body: body,
    );
    if (response.statusCode == 401) {
      throw const AppException(AppErrorCode.sessionExpired);
    }
    return response;
  }

  Future<String?> _readDeviceId(String origin) async {
    try {
      final raw = await _storage.getDeviceId(origin);
      final trimmed = raw?.trim();
      return (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    } catch (_) {
      return null;
    }
  }

  Map<String, String> _authHeaders(
    String token, {
    String? deviceId,
    Map<String, String>? extra,
  }) {
    return {
      ApiConstants.authorizationHeader: 'Bearer $token',
      ApiConstants.deviceIdHeader: ?deviceId,
      ...?extra,
    };
  }
}
