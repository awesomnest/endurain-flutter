import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/utils/validators.dart';
import 'package:endurain/l10n/app_localizations.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Forced password-change form shown when sign-in returns
/// `SignInStep.passwordChange`.
class PasswordChangeStep extends StatelessWidget {
  const PasswordChangeStep({
    super.key,
    required this.newPasswordController,
    required this.confirmPasswordController,
    required this.obscurePassword,
    required this.onTogglePasswordVisibility,
    required this.onSubmit,
    required this.onBack,
  });

  final TextEditingController newPasswordController;
  final TextEditingController confirmPasswordController;
  final bool obscurePassword;
  final ValueChanged<bool> onTogglePasswordVisibility;
  final VoidCallback onSubmit;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.passwordChangeMessage),
        const SizedBox(height: UIConstants.paddingStandard),
        AdaptiveTextFormField(
          label: l10n.newPassword,
          controller: newPasswordController,
          obscureText: obscurePassword,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.newPassword],
          autocorrect: false,
          enableSuggestions: false,
          prefixIcon: const AdaptiveIcon(
            materialIcon: Icons.lock,
            cupertinoIcon: CupertinoIcons.lock,
          ),
          validator: (value) =>
              Validators.validateRequired(value, l10n, l10n.newPassword),
        ),
        const SizedBox(height: UIConstants.paddingStandard),
        AdaptiveTextFormField(
          label: l10n.confirmNewPassword,
          controller: confirmPasswordController,
          obscureText: obscurePassword,
          textInputAction: TextInputAction.done,
          autofillHints: const [AutofillHints.newPassword],
          autocorrect: false,
          enableSuggestions: false,
          prefixIcon: const AdaptiveIcon(
            materialIcon: Icons.lock,
            cupertinoIcon: CupertinoIcons.lock,
          ),
          validator: (value) => value == newPasswordController.text
              ? null
              : l10n.passwordsDoNotMatch,
          onFieldSubmitted: (_) => onSubmit(),
        ),
        AdaptiveSwitchListTile(
          title: l10n.showPassword,
          value: !obscurePassword,
          onChanged: onTogglePasswordVisibility,
        ),
        const SizedBox(height: UIConstants.paddingLarge),
        AdaptiveButton(
          label: l10n.changePassword,
          onPressed: onSubmit,
          expand: true,
        ),
        const SizedBox(height: UIConstants.paddingStandard),
        AdaptiveButton(
          label: l10n.back,
          onPressed: onBack,
          variant: AdaptiveButtonVariant.secondary,
          expand: true,
        ),
      ],
    );
  }
}
