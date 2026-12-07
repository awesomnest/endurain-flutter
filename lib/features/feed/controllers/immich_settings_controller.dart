import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/features/feed/models/immich_models.dart';
import 'package:endurain/features/feed/services/immich_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';

/// State controller for `ImmichSettingsScreen`.
class ImmichSettingsController extends SafeNotifier {
  ImmichSettingsController({required ImmichService service})
    : _service = service;

  final ImmichService _service;

  ImmichConfig _config = ImmichConfig.unconfigured;
  bool _isLoading = false;
  bool _isSaving = false;
  bool _isTesting = false;
  bool _isDisconnecting = false;
  ImmichTestResult? _testResult;
  String? _statusMessage;
  String? _errorMessage;

  ImmichConfig get config => _config;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  bool get isTesting => _isTesting;
  bool get isDisconnecting => _isDisconnecting;
  bool get isBusy => _isSaving || _isTesting || _isDisconnecting;
  ImmichTestResult? get testResult => _testResult;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;

  Future<void> load() async {
    _isLoading = true;
    _errorMessage = null;
    notify();
    try {
      final loaded = await _service.getImmichConfig();
      if (isDisposed) {
        return;
      }
      _config = loaded;
    } on AppException catch (error) {
      if (!isDisposed) {
        _errorMessage = error.statusCode == 404
            ? 'Your Endurain server does not support Immich integration yet.'
            : (error.details ?? 'Could not load Immich settings.');
      }
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not load Immich settings.';
      }
    } finally {
      if (!isDisposed) {
        _isLoading = false;
        notify();
      }
    }
  }

  Future<void> testConnection({
    required String serverUrl,
    required String apiKey,
  }) async {
    if (isBusy) {
      return;
    }
    final cleanUrl = serverUrl.trim();
    final cleanKey = apiKey.trim();
    if (cleanUrl.isEmpty && !_config.configured) {
      _errorMessage = 'Enter your Immich server URL first.';
      notify();
      return;
    }
    if (cleanKey.isEmpty && !_config.hasApiKey) {
      _errorMessage = 'Enter an Immich API key to test the connection.';
      notify();
      return;
    }

    _isTesting = true;
    _errorMessage = null;
    _statusMessage = null;
    _testResult = null;
    notify();

    try {
      final result = await _service.testImmichConnection(
        serverUrl: cleanUrl.isEmpty ? null : cleanUrl,
        apiKey: cleanKey.isEmpty ? null : cleanKey,
      );
      if (isDisposed) {
        return;
      }
      _testResult = result;
      if (!result.ok) {
        _errorMessage = result.message ?? 'Immich connection test failed.';
      }
    } on AppException catch (error) {
      if (!isDisposed) {
        _errorMessage = error.details ?? 'Immich connection test failed.';
      }
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Immich connection test failed.';
      }
    } finally {
      if (!isDisposed) {
        _isTesting = false;
        notify();
      }
    }
  }

  Future<bool> save({
    required String serverUrl,
    required String apiKey,
    required bool enabled,
    required int timeBufferMinutes,
  }) async {
    if (isBusy) {
      return false;
    }
    final cleanUrl = serverUrl.trim();
    final cleanKey = apiKey.trim();
    if (cleanUrl.isEmpty) {
      _errorMessage = 'Immich server URL is required.';
      notify();
      return false;
    }
    final uri = Uri.tryParse(cleanUrl);
    if (uri == null ||
        !uri.hasScheme ||
        (!uri.isScheme('http') && !uri.isScheme('https'))) {
      _errorMessage = 'Enter a valid http:// or https:// Immich URL.';
      notify();
      return false;
    }
    if (cleanKey.isEmpty && !_config.hasApiKey) {
      _errorMessage = 'Immich API key is required.';
      notify();
      return false;
    }

    _isSaving = true;
    _errorMessage = null;
    _statusMessage = null;
    notify();

    try {
      final saved = await _service.saveImmichConfig(
        serverUrl: cleanUrl,
        apiKey: cleanKey.isEmpty ? null : cleanKey,
        enabled: enabled,
        timeBufferMinutes: timeBufferMinutes.clamp(0, 360),
      );
      if (isDisposed) {
        return false;
      }
      _config = saved;
      _statusMessage = 'Immich settings saved.';
      return true;
    } on AppException catch (error) {
      if (!isDisposed) {
        _errorMessage = error.details ?? 'Could not save Immich settings.';
      }
      return false;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not save Immich settings.';
      }
      return false;
    } finally {
      if (!isDisposed) {
        _isSaving = false;
        notify();
      }
    }
  }

  Future<bool> disconnect() async {
    if (isBusy) {
      return false;
    }
    _isDisconnecting = true;
    _errorMessage = null;
    _statusMessage = null;
    _testResult = null;
    notify();

    try {
      await _service.disconnectImmich();
      if (isDisposed) {
        return false;
      }
      _config = ImmichConfig.unconfigured;
      _statusMessage = 'Immich disconnected.';
      return true;
    } on AppException catch (error) {
      if (!isDisposed) {
        _errorMessage = error.details ?? 'Could not disconnect Immich.';
      }
      return false;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not disconnect Immich.';
      }
      return false;
    } finally {
      if (!isDisposed) {
        _isDisconnecting = false;
        notify();
      }
    }
  }
}
