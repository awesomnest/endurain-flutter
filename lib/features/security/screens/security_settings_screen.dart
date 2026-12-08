import 'dart:async';

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/features/security/controllers/security_controller.dart';
import 'package:endurain/features/security/widgets/api_key_create_sheet.dart';
import 'package:endurain/features/security/widgets/mfa_setup_sheet.dart';
import 'package:endurain/features/security/widgets/security_sessions_section.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:endurain/shared/widgets/step_up_verification_dialog.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Account security screen: password change, TOTP 2FA & backup codes, active
/// sessions, known devices, and API keys.
class SecuritySettingsScreen extends StatefulWidget {
  const SecuritySettingsScreen({
    super.key,
    this.controller,
    this.createController,
    this.urlLauncher = const UrlLauncherService(),
    this.onOpenWebSecurity,
  }) : assert(
         controller != null || createController != null,
         'Pass a controller or a factory for one.',
       );

  final SecurityController? controller;
  final SecurityController Function()? createController;
  final UrlLauncherService urlLauncher;
  final VoidCallback? onOpenWebSecurity;

  @override
  State<SecuritySettingsScreen> createState() => _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState extends State<SecuritySettingsScreen>
    with OwnedControllers {
  late final SecurityController _controller;

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
    );
    unawaited(_controller.load());
  }

  Future<StepUpPayload?> _promptStepUp(String title, String subtitle) {
    return showStepUpVerificationDialog(
      context,
      hasLocalPassword: _controller.meta.hasLocalPassword,
      mfaEnabled: _controller.mfaStatus.mfaEnabled,
      title: title,
      subtitle: subtitle,
      onOpenWebSecurity: widget.onOpenWebSecurity,
    );
  }

  Future<void> _openChangePassword() async {
    final newPwdController = TextEditingController();
    final confirmController = TextEditingController();
    var revokeOthers = true;
    final result = await showDialog<(String, bool)>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Change Password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: newPwdController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'New password',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              TextField(
                controller: confirmController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirm new password',
                  border: OutlineInputBorder(),
                ),
              ),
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
                final pwd = newPwdController.text;
                if (pwd.isEmpty || pwd != confirmController.text) return;
                Navigator.of(dialogContext).pop((pwd, revokeOthers));
              },
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    final stepUp = await _promptStepUp(
      'Verify Identity',
      'Confirm your current credentials to update your password.',
    );
    if (stepUp == null || !mounted) return;
    final ok = await _controller.changePassword(
      newPassword: result.$1,
      stepUp: stepUp,
      revokeOtherSessions: result.$2,
    );
    _showSnack(ok ? 'Password changed' : 'Could not change password');
  }

  Future<void> _startEnableMfa() async {
    final setup = await _controller.startMfaSetup();
    if (setup == null || !mounted) {
      _showSnack('Could not start 2FA setup');
      return;
    }
    final input = await showMfaSetupSheet(
      context,
      setupData: setup,
      accountLabel: _controller.meta.accountLabel,
      urlLauncher: widget.urlLauncher,
    );
    if (input == null || !mounted) return;
    final stepUp = await showStepUpVerificationDialog(
      context,
      hasLocalPassword: _controller.meta.hasLocalPassword,
      mfaEnabled: false,
      title: 'Confirm Enabling 2FA',
      subtitle: 'Enter your current password to activate two-factor auth.',
      onOpenWebSecurity: widget.onOpenWebSecurity,
    );
    if (stepUp == null || !mounted) return;
    final codes = await _controller.enableMfa(
      totpCode: input.totpCode,
      stepUp: stepUp,
      revokeOtherSessions: input.revokeOtherSessions,
    );
    if (!mounted) return;
    if (codes == null) {
      _showSnack('Could not enable 2FA');
      return;
    }
    await showBackupCodesDialog(context, backupCodes: codes);
  }

  Future<void> _disableMfa() async {
    final stepUp = await _promptStepUp(
      'Disable Two-Factor Auth',
      'Disabling 2FA weakens account security. Verify your identity to continue.',
    );
    if (stepUp == null || !mounted) return;
    final ok = await _controller.disableMfa(stepUp: stepUp);
    _showSnack(ok ? 'Two-factor auth disabled' : 'Could not disable 2FA');
  }

  Future<void> _regenerateBackupCodes() async {
    final stepUp = await _promptStepUp(
      'Regenerate Backup Codes',
      'This invalidates all previous backup codes.',
    );
    if (stepUp == null || !mounted) return;
    final codes = await _controller.regenerateBackupCodes(stepUp: stepUp);
    if (!mounted) return;
    if (codes == null) {
      _showSnack('Could not regenerate backup codes');
      return;
    }
    await showBackupCodesDialog(context, backupCodes: codes);
  }

  Future<void> _createApiKey() async {
    final input = await showApiKeyCreateSheet(context);
    if (input == null || !mounted) return;
    final stepUp = await _promptStepUp(
      'Authorize API Key',
      'Verify your identity to issue "${input.name}".',
    );
    if (stepUp == null || !mounted) return;
    final created = await _controller.createApiKey(
      name: input.name,
      scopes: input.scopes,
      expiresAt: input.expiresAt,
      stepUp: stepUp,
    );
    if (!mounted) return;
    if (created == null) {
      _showSnack('Could not create API key');
      return;
    }
    await showCreatedApiKeyDialog(context, created: created);
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      title: 'Security',
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          if (_controller.isLoading &&
              _controller.sessions.isEmpty &&
              _controller.apiKeys.isEmpty) {
            return const Center(child: AdaptiveLoadingIndicator());
          }
          return RefreshIndicator(
            onRefresh: _controller.load,
            child: ListView(
              padding: readableContentPadding(context),
              children: [
                _buildPasswordCard(context),
                const SizedBox(height: UIConstants.paddingStandard),
                _buildMfaCard(context),
                const SizedBox(height: UIConstants.paddingStandard),
                SecuritySessionsSection(
                  sessions: _controller.sessions,
                  devices: _controller.devices,
                  isBusy: _controller.isBusy,
                  onRevokeSession: (session) async {
                    final ok = await _controller.revokeSession(session.id);
                    _showSnack(
                      ok ? 'Session revoked' : 'Could not revoke session',
                    );
                  },
                  onRevokeOtherSessions: () async {
                    final ok = await _controller.revokeOtherSessions();
                    _showSnack(
                      ok
                          ? 'Other sessions signed out'
                          : 'Could not revoke sessions',
                    );
                  },
                  onForgetDevice: (device) async {
                    final stepUp = await _promptStepUp(
                      'Forget Device',
                      'Forgetting ${device.displayLabel} will also sign it out.',
                    );
                    if (stepUp == null || !mounted) return;
                    final ok = await _controller.deleteDevice(device.id, stepUp);
                    _showSnack(
                      ok ? 'Device forgotten' : 'Could not forget device',
                    );
                  },
                  onForgetOtherDevices: () async {
                    final stepUp = await _promptStepUp(
                      'Forget Other Devices',
                      'All other recognized devices will be signed out.',
                    );
                    if (stepUp == null || !mounted) return;
                    final ok = await _controller.deleteOtherDevices(stepUp);
                    _showSnack(
                      ok
                          ? 'Other devices forgotten'
                          : 'Could not forget devices',
                    );
                  },
                ),
                const SizedBox(height: UIConstants.paddingStandard),
                _buildApiKeysCard(context),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPasswordCard(BuildContext context) {
    final hasPassword = _controller.meta.hasLocalPassword;
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.password_rounded),
        title: const Text('Password'),
        subtitle: Text(
          hasPassword
              ? 'Update your account password'
              : 'Managed via SSO (no local password set)',
        ),
        trailing: hasPassword
            ? const Icon(Icons.chevron_right_rounded)
            : null,
        onTap: hasPassword ? _openChangePassword : null,
      ),
    );
  }

  Widget _buildMfaCard(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = _controller.mfaStatus.mfaEnabled;
    final backup = _controller.backupCodesStatus;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.shield_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Two-Factor Authentication (TOTP)',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              enabled
                  ? 'Enabled (${_controller.mfaStatus.factorCount} factor'
                        '${_controller.mfaStatus.factorCount == 1 ? '' : 's'})'
                  : 'Not enabled. Protect your account with an authenticator app.',
              style: theme.textTheme.bodyMedium,
            ),
            if (enabled && backup != null) ...[
              const SizedBox(height: 4),
              Text(
                'Backup codes remaining: ${backup.unused} of ${backup.total}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: UIConstants.paddingMedium),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!enabled)
                  FilledButton(
                    onPressed: _controller.isBusy ? null : _startEnableMfa,
                    child: const Text('Enable 2FA'),
                  )
                else ...[
                  FilledButton.tonal(
                    onPressed:
                        _controller.isBusy ? null : _regenerateBackupCodes,
                    child: const Text('Regenerate Backup Codes'),
                  ),
                  OutlinedButton(
                    onPressed: _controller.isBusy ? null : _disableMfa,
                    child: const Text('Disable 2FA'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildApiKeysCard(BuildContext context) {
    final theme = Theme.of(context);
    final keys = _controller.apiKeys;
    final dateFmt = DateFormat('yyyy-MM-dd');

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'API Keys (${keys.length})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilledButton.tonalIcon(
                  onPressed: _controller.isBusy ? null : _createApiKey,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Create'),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            if (keys.isEmpty)
              Text(
                'No API keys created yet.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              for (var i = 0; i < keys.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(keys[i].name),
                  subtitle: Text(
                    '${keys[i].keyPrefix}… · '
                    '${keys[i].isActive ? 'Active' : 'Revoked'} · '
                    'Expires ${dateFmt.format(keys[i].expiresAt.toLocal())}'
                    '${keys[i].lastUsedAt != null ? ' · Last used ${dateFmt.format(keys[i].lastUsedAt!.toLocal())}' : ''}\n'
                    '${keys[i].scopes.join(', ')}',
                  ),
                  isThreeLine: true,
                  trailing: PopupMenuButton<String>(
                    onSelected: (action) async {
                      if (action == 'revoke') {
                        final ok = await _controller.revokeApiKey(keys[i].id);
                        _showSnack(
                          ok ? 'API key revoked' : 'Could not revoke API key',
                        );
                      } else if (action == 'delete') {
                        final ok = await _controller.deleteApiKey(keys[i].id);
                        _showSnack(
                          ok ? 'API key deleted' : 'Could not delete API key',
                        );
                      }
                    },
                    itemBuilder: (_) => [
                      if (keys[i].isActive)
                        const PopupMenuItem(
                          value: 'revoke',
                          child: Text('Revoke'),
                        ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete permanently'),
                      ),
                    ],
                  ),
                ),
              ],
          ],
        ),
      ),
    );
  }
}
