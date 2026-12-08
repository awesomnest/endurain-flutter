import 'package:endurain/core/constants/ui_constants.dart';
import 'package:material_ui/material_ui.dart';

/// Step-up verification credentials submitted for sensitive account actions.
@immutable
class StepUpPayload {
  const StepUpPayload({this.currentPassword, this.mfaCode});

  final String? currentPassword;
  final String? mfaCode;

  Map<String, dynamic> toJson() {
    final pwd = currentPassword?.trim();
    final code = mfaCode?.trim();
    return <String, dynamic>{
      if (pwd != null && pwd.isNotEmpty) 'current_password': pwd,
      if (code != null && code.isNotEmpty) 'mfa_code': code,
    };
  }
}

/// Prompts the user for step-up verification (current password and/or 6-digit
/// MFA or backup code).
///
/// Passwordless SSO accounts (`!hasLocalPassword`) cannot complete password
/// step-up inside the mobile dialog; they are shown an informational notice
/// with an optional button to open `/settings/security` on the web app.
Future<StepUpPayload?> showStepUpVerificationDialog(
  BuildContext context, {
  required bool hasLocalPassword,
  required bool mfaEnabled,
  required String title,
  String? subtitle,
  VoidCallback? onOpenWebSecurity,
}) {
  if (!hasLocalPassword) {
    return showDialog<StepUpPayload>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (subtitle != null && subtitle.isNotEmpty) ...[
              Text(subtitle),
              const SizedBox(height: UIConstants.paddingMedium),
            ],
            const Text(
              'Your account signs in with SSO and has no local password. '
              'Please verify this sensitive action in the web app under '
              'Settings > Security.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
          if (onOpenWebSecurity != null)
            FilledButton.icon(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                onOpenWebSecurity();
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Open Web Security'),
            ),
        ],
      ),
    );
  }

  return showDialog<StepUpPayload>(
    context: context,
    builder: (_) => _StepUpVerificationDialog(
      mfaEnabled: mfaEnabled,
      title: title,
      subtitle: subtitle,
    ),
  );
}

class _StepUpVerificationDialog extends StatefulWidget {
  const _StepUpVerificationDialog({
    required this.mfaEnabled,
    required this.title,
    this.subtitle,
  });

  final bool mfaEnabled;
  final String title;
  final String? subtitle;

  @override
  State<_StepUpVerificationDialog> createState() =>
      _StepUpVerificationDialogState();
}

class _StepUpVerificationDialogState extends State<_StepUpVerificationDialog> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _mfaController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _passwordController.dispose();
    _mfaController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final password = _passwordController.text;
    final mfa = _mfaController.text.trim();
    Navigator.of(context).pop(
      StepUpPayload(
        currentPassword: password,
        mfaCode: widget.mfaEnabled ? mfa : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                Text(
                  widget.subtitle!,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: UIConstants.paddingMedium),
              ],
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                autofocus: true,
                textInputAction: widget.mfaEnabled
                    ? TextInputAction.next
                    : TextInputAction.done,
                onFieldSubmitted: (_) {
                  if (!widget.mfaEnabled) _submit();
                },
                decoration: InputDecoration(
                  labelText: 'Current password',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(
                      () => _obscurePassword = !_obscurePassword,
                    ),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Enter your current password';
                  }
                  return null;
                },
              ),
              if (widget.mfaEnabled) ...[
                const SizedBox(height: UIConstants.paddingMedium),
                TextFormField(
                  controller: _mfaController,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(
                    labelText: '2FA or backup code',
                    hintText: '123456 or XXXX-XXXX',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final trimmed = value?.trim() ?? '';
                    if (trimmed.isEmpty) {
                      return 'Enter your 6-digit code or backup code';
                    }
                    return null;
                  },
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Verify'),
        ),
      ],
    );
  }
}
