import 'dart:async';

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/profile/controllers/profile_controller.dart';
import 'package:endurain/features/profile/models/profile_models.dart';
import 'package:endurain/features/profile/widgets/profile_avatar_header.dart';
import 'package:endurain/features/profile/widgets/profile_details_form.dart';
import 'package:endurain/features/profile/widgets/profile_privacy_section.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:endurain/shared/widgets/step_up_verification_dialog.dart';
import 'package:material_ui/material_ui.dart';

/// Full profile, avatar, email/username change, and default activity privacy
/// settings screen.
class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({
    super.key,
    this.controller,
    this.createController,
    this.onPickAvatarFile,
    this.onOpenWebSecurity,
  }) : assert(
         controller != null || createController != null,
         'Pass a controller or a factory for one.',
       );

  final ProfileController? controller;
  final ProfileController Function()? createController;
  final Future<String?> Function()? onPickAvatarFile;
  final VoidCallback? onOpenWebSecurity;

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen>
    with OwnedControllers {
  late final ProfileController _controller;

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
    );
    unawaited(_controller.load());
  }

  Future<void> _pickAndUploadAvatar() async {
    final picker = widget.onPickAvatarFile;
    if (picker == null) return;
    final path = await picker();
    if (path == null || path.isEmpty || !mounted) return;
    final ok = await _controller.uploadAvatar(path);
    _showSnack(ok ? 'Profile photo updated' : 'Could not upload photo');
  }

  Future<void> _deleteAvatar() async {
    final ok = await _controller.deleteAvatar();
    _showSnack(ok ? 'Profile photo removed' : 'Could not remove photo');
  }

  Future<void> _openChangeEmail(UserProfile profile) async {
    final result = await _promptIdentityChange(
      title: 'Change Email',
      fieldLabel: 'New email address',
      initialValue: profile.pendingEmail ?? '',
    );
    if (result == null || !mounted) return;
    final stepUp = await showStepUpVerificationDialog(
      context,
      hasLocalPassword: profile.hasLocalPassword,
      mfaEnabled: profile.mfaEnabled,
      title: 'Verify Identity',
      subtitle: 'Confirm your credentials to change your email address.',
      onOpenWebSecurity: widget.onOpenWebSecurity,
    );
    if (stepUp == null || !mounted) return;
    final ok = await _controller.requestEmailChange(
      result.$1,
      stepUp,
      revokeOtherSessions: result.$2,
    );
    _showSnack(
      ok ? 'Email change requested' : 'Could not request email change',
    );
  }

  Future<void> _openChangeUsername(UserProfile profile) async {
    final result = await _promptIdentityChange(
      title: 'Change Username',
      fieldLabel: 'New username',
      initialValue: profile.username,
    );
    if (result == null || !mounted) return;
    final stepUp = await showStepUpVerificationDialog(
      context,
      hasLocalPassword: profile.hasLocalPassword,
      mfaEnabled: profile.mfaEnabled,
      title: 'Verify Identity',
      subtitle: 'Confirm your credentials to change your username.',
      onOpenWebSecurity: widget.onOpenWebSecurity,
    );
    if (stepUp == null || !mounted) return;
    final ok = await _controller.changeUsername(
      result.$1,
      stepUp,
      revokeOtherSessions: result.$2,
    );
    _showSnack(ok ? 'Username updated' : 'Could not update username');
  }

  Future<(String, bool)?> _promptIdentityChange({
    required String title,
    required String fieldLabel,
    required String initialValue,
  }) {
    final input = TextEditingController(text: initialValue);
    var revokeOthers = true;
    return showDialog<(String, bool)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: input,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: fieldLabel,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: UIConstants.paddingCompact),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Sign out other sessions'),
                value: revokeOthers,
                onChanged: (v) =>
                    setDialogState(() => revokeOthers = v ?? true),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final val = input.text.trim();
                if (val.isEmpty) return;
                Navigator.of(dialogContext).pop((val, revokeOthers));
              },
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      title: 'Profile & Privacy',
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final profile = _controller.profile;
          if (_controller.isLoading && profile == null) {
            return const Center(child: AdaptiveLoadingIndicator());
          }
          if (profile == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not load profile.'),
                  const SizedBox(height: UIConstants.paddingCompact),
                  FilledButton(
                    onPressed: _controller.load,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            );
          }
          final privacy = _controller.privacySettings;
          return RefreshIndicator(
            onRefresh: _controller.load,
            child: ListView(
              padding: readableContentPadding(context),
              children: [
                ProfileAvatarHeader(
                  profile: profile,
                  isUploading: _controller.isUploadingAvatar,
                  onChangePhoto: widget.onPickAvatarFile != null
                      ? _pickAndUploadAvatar
                      : null,
                  onRemovePhoto: _deleteAvatar,
                  onResendEmailChange: () async {
                    final ok = await _controller.resendEmailChange();
                    _showSnack(
                      ok
                          ? 'Verification email resent'
                          : 'Could not resend email',
                    );
                  },
                  onCancelEmailChange: () async {
                    final ok = await _controller.cancelEmailChange();
                    _showSnack(
                      ok
                          ? 'Pending email change cancelled'
                          : 'Could not cancel email change',
                    );
                  },
                ),
                const SizedBox(height: UIConstants.paddingStandard),
                ProfileDetailsForm(
                  key: ValueKey<int>(profile.version),
                  profile: profile,
                  isSaving: _controller.isSaving,
                  onSave: (draft) async {
                    final ok = await _controller.saveProfile(draft);
                    _showSnack(
                      ok ? 'Profile saved' : 'Could not save profile',
                    );
                  },
                ),
                const SizedBox(height: UIConstants.paddingStandard),
                Card(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.email_outlined),
                        title: const Text('Change Email'),
                        subtitle: Text(profile.email),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _openChangeEmail(profile),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.alternate_email_rounded),
                        title: const Text('Change Username'),
                        subtitle: Text('@${profile.username}'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => _openChangeUsername(profile),
                      ),
                    ],
                  ),
                ),
                if (privacy != null) ...[
                  const SizedBox(height: UIConstants.paddingStandard),
                  ProfilePrivacySection(
                    settings: privacy,
                    isSaving: _controller.isSaving,
                    onSave: (next) async {
                      final ok = await _controller.savePrivacySettings(next);
                      _showSnack(
                        ok
                            ? 'Privacy settings saved'
                            : 'Could not save privacy settings',
                      );
                    },
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
