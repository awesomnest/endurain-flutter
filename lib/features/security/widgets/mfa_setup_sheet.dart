import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/features/security/models/security_models.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Result captured from [showMfaSetupSheet] before final step-up verification.
@immutable
class MfaSetupVerificationInput {
  const MfaSetupVerificationInput({
    required this.totpCode,
    required this.revokeOtherSessions,
  });

  final String totpCode;
  final bool revokeOtherSessions;
}

/// Opens the TOTP 2FA enrollment sheet with Base64 PNG QR rendering, copyable
/// secret, `otpauth://` launcher button, and 6-digit code input.
Future<MfaSetupVerificationInput?> showMfaSetupSheet(
  BuildContext context, {
  required MfaSetupData setupData,
  required String accountLabel,
  required UrlLauncherService urlLauncher,
}) {
  return showModalBottomSheet<MfaSetupVerificationInput>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
      ),
      child: _MfaSetupSheet(
        setupData: setupData,
        accountLabel: accountLabel,
        urlLauncher: urlLauncher,
      ),
    ),
  );
}

/// Displays one-time MFA backup codes with a Copy All action.
Future<void> showBackupCodesDialog(
  BuildContext context, {
  required GeneratedBackupCodes backupCodes,
}) {
  final allCodesText = backupCodes.codes.join('\n');
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Save Your Backup Codes'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Store these one-time recovery codes in a safe place. '
              'They will not be shown again.',
            ),
            const SizedBox(height: UIConstants.paddingMedium),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(UIConstants.paddingMedium),
              decoration: BoxDecoration(
                color: Theme.of(dialogContext).colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: SelectableText(
                allCodesText,
                style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
                  fontFamily: 'monospace',
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: allCodesText));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Backup codes copied')),
            );
          },
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('Copy All'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('I Saved Them'),
        ),
      ],
    ),
  );
}

class _MfaSetupSheet extends StatefulWidget {
  const _MfaSetupSheet({
    required this.setupData,
    required this.accountLabel,
    required this.urlLauncher,
  });

  final MfaSetupData setupData;
  final String accountLabel;
  final UrlLauncherService urlLauncher;

  @override
  State<_MfaSetupSheet> createState() => _MfaSetupSheetState();
}

class _MfaSetupSheetState extends State<_MfaSetupSheet> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  bool _revokeOtherSessions = true;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      MfaSetupVerificationInput(
        totpCode: _codeController.text.trim(),
        revokeOtherSessions: _revokeOtherSessions,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qrBytes = widget.setupData.decodeQrBytes();
    final otpUri = widget.setupData.buildOtpAuthUri(widget.accountLabel);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(UIConstants.paddingStandard),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Set Up Two-Factor Auth',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            Text(
              'Scan this QR code with your authenticator app or open it directly.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: UIConstants.paddingMedium),
            if (qrBytes != null)
              Center(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Image.memory(
                    qrBytes,
                    width: 196,
                    height: 196,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            const SizedBox(height: UIConstants.paddingMedium),
            OutlinedButton.icon(
              onPressed: () =>
                  widget.urlLauncher.launchExternalApplication(otpUri),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Open in Authenticator App'),
            ),
            const SizedBox(height: UIConstants.paddingMedium),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Manual setup secret'),
              subtitle: SelectableText(
                widget.setupData.secret,
                style: const TextStyle(fontFamily: 'monospace'),
              ),
              trailing: IconButton(
                tooltip: 'Copy secret',
                icon: const Icon(Icons.copy_rounded),
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: widget.setupData.secret),
                  );
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Secret copied')),
                  );
                },
              ),
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            TextFormField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: '6-digit verification code',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (!RegExp(r'^[0-9]{6}$').hasMatch(trimmed)) {
                  return 'Enter the 6-digit code from your app';
                }
                return null;
              },
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sign out other sessions after enabling'),
              value: _revokeOtherSessions,
              onChanged: (v) =>
                  setState(() => _revokeOtherSessions = v ?? true),
            ),
            const SizedBox(height: UIConstants.paddingMedium),
            FilledButton(
              onPressed: _submit,
              child: const Text('Continue to Verification'),
            ),
          ],
        ),
      ),
    );
  }
}
