import 'package:endurain/features/profile/models/profile_models.dart';
import 'package:endurain/features/profile/services/profile_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';
import 'package:endurain/shared/widgets/step_up_verification_dialog.dart';

/// Controller for profile details, avatar management, email/username changes,
/// and default activity privacy settings.
class ProfileController extends SafeNotifier {
  ProfileController({required ProfileService service}) : _service = service;

  final ProfileService _service;

  UserProfile? _profile;
  UserPrivacySettings? _privacySettings;
  bool _isLoading = false;
  bool _isSaving = false;
  bool _isUploadingAvatar = false;

  UserProfile? get profile => _profile;
  UserPrivacySettings? get privacySettings => _privacySettings;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  bool get isUploadingAvatar => _isUploadingAvatar;

  Future<void> load() async {
    _isLoading = true;
    notify();
    try {
      final results = await Future.wait<Object>([
        _service.getProfile(),
        _service.getPrivacySettings(),
      ]);
      _profile = results[0] as UserProfile;
      _privacySettings = results[1] as UserPrivacySettings;
    } catch (_) {
      // Leave existing profile state; UI displays retry state when null.
    } finally {
      _isLoading = false;
      notify();
    }
  }

  Future<bool> saveProfile(ProfileUpdateDraft draft) async {
    final current = _profile;
    if (current == null) return false;
    _isSaving = true;
    notify();
    try {
      _profile = await _service.updateProfile(draft, current.version);
      return true;
    } catch (_) {
      return false;
    } finally {
      _isSaving = false;
      notify();
    }
  }

  Future<bool> uploadAvatar(String filePath) async {
    _isUploadingAvatar = true;
    notify();
    try {
      final newUrl = await _service.uploadAvatar(filePath);
      if (_profile != null) {
        _profile = _profile!.copyWith(photoPath: newUrl);
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      _isUploadingAvatar = false;
      notify();
    }
  }

  Future<bool> deleteAvatar() async {
    _isUploadingAvatar = true;
    notify();
    try {
      await _service.deleteAvatar();
      if (_profile != null) {
        _profile = _profile!.copyWith(clearPhotoPath: true);
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      _isUploadingAvatar = false;
      notify();
    }
  }

  Future<bool> requestEmailChange(
    String email,
    StepUpPayload stepUp, {
    bool revokeOtherSessions = true,
  }) async {
    _isSaving = true;
    notify();
    try {
      _profile = await _service.requestEmailChange(
        email,
        stepUp,
        revokeOtherSessions: revokeOtherSessions,
      );
      return true;
    } catch (_) {
      return false;
    } finally {
      _isSaving = false;
      notify();
    }
  }

  Future<bool> resendEmailChange() async {
    _isSaving = true;
    notify();
    try {
      await _service.resendEmailChange();
      return true;
    } catch (_) {
      return false;
    } finally {
      _isSaving = false;
      notify();
    }
  }

  Future<bool> cancelEmailChange() async {
    _isSaving = true;
    notify();
    try {
      await _service.cancelEmailChange();
      if (_profile != null) {
        _profile = _profile!.copyWith(clearPendingEmail: true);
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      _isSaving = false;
      notify();
    }
  }

  Future<bool> changeUsername(
    String username,
    StepUpPayload stepUp, {
    bool revokeOtherSessions = true,
  }) async {
    _isSaving = true;
    notify();
    try {
      _profile = await _service.changeUsername(
        username,
        stepUp,
        revokeOtherSessions: revokeOtherSessions,
      );
      return true;
    } catch (_) {
      return false;
    } finally {
      _isSaving = false;
      notify();
    }
  }

  Future<bool> savePrivacySettings(UserPrivacySettings next) async {
    final version =
        _privacySettings?.version ?? _profile?.privacySettingsVersion ?? 1;
    _isSaving = true;
    notify();
    try {
      final updated = await _service.updatePrivacySettings(next, version);
      _privacySettings = updated;
      if (_profile != null) {
        _profile = _profile!.copyWith(privacySettingsVersion: updated.version);
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      _isSaving = false;
      notify();
    }
  }
}
