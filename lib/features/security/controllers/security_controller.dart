import 'package:endurain/features/security/models/security_models.dart';
import 'package:endurain/features/security/services/security_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';
import 'package:endurain/shared/widgets/step_up_verification_dialog.dart';

/// Controller managing account security: password change, TOTP 2FA, backup
/// codes, active sessions, known devices, and API keys.
class SecurityController extends SafeNotifier {
  SecurityController({required SecurityService service}) : _service = service;

  final SecurityService _service;

  AccountSecurityMeta _meta = const AccountSecurityMeta(
    hasLocalPassword: true,
    accountLabel: 'user',
  );
  MfaStatus _mfaStatus = const MfaStatus(mfaEnabled: false);
  BackupCodesStatus? _backupCodesStatus;
  List<UserSessionItem> _sessions = const <UserSessionItem>[];
  List<KnownDeviceItem> _devices = const <KnownDeviceItem>[];
  List<UserApiKeyItem> _apiKeys = const <UserApiKeyItem>[];
  bool _isLoading = false;
  bool _isBusy = false;

  AccountSecurityMeta get meta => _meta;
  MfaStatus get mfaStatus => _mfaStatus;
  BackupCodesStatus? get backupCodesStatus => _backupCodesStatus;
  List<UserSessionItem> get sessions => _sessions;
  List<KnownDeviceItem> get devices => _devices;
  List<UserApiKeyItem> get apiKeys => _apiKeys;
  bool get isLoading => _isLoading;
  bool get isBusy => _isBusy;

  Future<void> load() async {
    _isLoading = true;
    notify();
    try {
      final results = await Future.wait<Object>([
        _service.getAccountSecurityMeta(),
        _service.getMfaStatus(),
        _service.getBackupCodesStatus(),
        _service.listSessions(),
        _service.listKnownDevices(),
        _service.listApiKeys(),
      ]);
      _meta = results[0] as AccountSecurityMeta;
      _mfaStatus = results[1] as MfaStatus;
      _backupCodesStatus = results[2] as BackupCodesStatus;
      _sessions = results[3] as List<UserSessionItem>;
      _devices = results[4] as List<KnownDeviceItem>;
      _apiKeys = results[5] as List<UserApiKeyItem>;
    } catch (_) {
      // Preserve last known state; user can pull to refresh.
    } finally {
      _isLoading = false;
      notify();
    }
  }

  Future<bool> changePassword({
    required String newPassword,
    required StepUpPayload stepUp,
    bool revokeOtherSessions = true,
  }) => _runBool(() async {
    await _service.changePassword(
      newPassword: newPassword,
      stepUp: stepUp,
      revokeOtherSessions: revokeOtherSessions,
    );
    await _refreshSessionsAndDevices();
  });

  Future<MfaSetupData?> startMfaSetup() async {
    _isBusy = true;
    notify();
    try {
      return await _service.startMfaSetup();
    } catch (_) {
      return null;
    } finally {
      _isBusy = false;
      notify();
    }
  }

  Future<GeneratedBackupCodes?> enableMfa({
    required String totpCode,
    required StepUpPayload stepUp,
    bool revokeOtherSessions = true,
  }) async {
    _isBusy = true;
    notify();
    try {
      final codes = await _service.enableMfa(
        totpCode: totpCode,
        stepUp: stepUp,
        revokeOtherSessions: revokeOtherSessions,
      );
      await _refreshMfaAndSessions();
      return codes;
    } catch (_) {
      return null;
    } finally {
      _isBusy = false;
      notify();
    }
  }

  Future<bool> disableMfa({
    required StepUpPayload stepUp,
    bool revokeOtherSessions = true,
  }) => _runBool(() async {
    await _service.disableMfa(
      stepUp: stepUp,
      revokeOtherSessions: revokeOtherSessions,
    );
    await _refreshMfaAndSessions();
  });

  Future<GeneratedBackupCodes?> regenerateBackupCodes({
    required StepUpPayload stepUp,
    bool revokeOtherSessions = true,
  }) async {
    _isBusy = true;
    notify();
    try {
      final codes = await _service.regenerateBackupCodes(
        stepUp: stepUp,
        revokeOtherSessions: revokeOtherSessions,
      );
      _backupCodesStatus = await _service.getBackupCodesStatus();
      return codes;
    } catch (_) {
      return null;
    } finally {
      _isBusy = false;
      notify();
    }
  }

  Future<bool> revokeSession(String sessionId) => _runBool(() async {
    await _service.revokeSession(sessionId);
    _sessions = _sessions.where((s) => s.id != sessionId).toList();
  });

  Future<bool> revokeOtherSessions() => _runBool(() async {
    await _service.revokeOtherSessions();
    _sessions = _sessions.where((s) => s.isCurrent).toList();
  });

  Future<bool> deleteDevice(String deviceId, StepUpPayload stepUp) =>
      _runBool(() async {
        await _service.deleteDevice(deviceId, stepUp);
        await _refreshSessionsAndDevices();
      });

  Future<bool> deleteOtherDevices(StepUpPayload stepUp) => _runBool(() async {
    await _service.deleteOtherDevices(stepUp);
    await _refreshSessionsAndDevices();
  });

  Future<CreatedApiKey?> createApiKey({
    required String name,
    required List<String> scopes,
    DateTime? expiresAt,
    required StepUpPayload stepUp,
  }) async {
    _isBusy = true;
    notify();
    try {
      final created = await _service.createApiKey(
        name: name,
        scopes: scopes,
        expiresAt: expiresAt,
        stepUp: stepUp,
      );
      _apiKeys = [created.item, ..._apiKeys];
      return created;
    } catch (_) {
      return null;
    } finally {
      _isBusy = false;
      notify();
    }
  }

  Future<bool> revokeApiKey(String apiKeyId) => _runBool(() async {
    await _service.revokeApiKey(apiKeyId);
    _apiKeys = await _service.listApiKeys();
  });

  Future<bool> deleteApiKey(String apiKeyId) => _runBool(() async {
    await _service.deleteApiKey(apiKeyId);
    _apiKeys = _apiKeys.where((k) => k.id != apiKeyId).toList();
  });

  Future<bool> _runBool(Future<void> Function() action) async {
    _isBusy = true;
    notify();
    try {
      await action();
      return true;
    } catch (_) {
      return false;
    } finally {
      _isBusy = false;
      notify();
    }
  }

  Future<void> _refreshMfaAndSessions() async {
    final results = await Future.wait<Object>([
      _service.getMfaStatus(),
      _service.getBackupCodesStatus(),
      _service.listSessions(),
      _service.listKnownDevices(),
    ]);
    _mfaStatus = results[0] as MfaStatus;
    _backupCodesStatus = results[1] as BackupCodesStatus;
    _sessions = results[2] as List<UserSessionItem>;
    _devices = results[3] as List<KnownDeviceItem>;
  }

  Future<void> _refreshSessionsAndDevices() async {
    final results = await Future.wait<Object>([
      _service.listSessions(),
      _service.listKnownDevices(),
    ]);
    _sessions = results[0] as List<UserSessionItem>;
    _devices = results[1] as List<KnownDeviceItem>;
  }
}
