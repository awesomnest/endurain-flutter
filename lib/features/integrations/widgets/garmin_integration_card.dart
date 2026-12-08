import 'package:endurain/core/constants/ui_constants.dart';
import 'package:material_ui/material_ui.dart';

/// Prompts the user for the Garmin Connect MFA code when a running
/// `garmin_link` job sets `mfaRequired == true`.
Future<String?> showGarminMfaDialog(BuildContext context) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _GarminMfaDialog(),
  );
}

/// Card displaying Garmin Connect status and actions (Sign-In dialog with
/// Garmin China toggle, inline MFA banner/button when required, Sync
/// Activities, Sync Gear, Sync Health max 31d, and Disconnect with Step-Up).
class GarminIntegrationCard extends StatelessWidget {
  const GarminIntegrationCard({
    super.key,
    required this.isLinked,
    required this.isBusy,
    required this.isMfaRequired,
    required this.onSignIn,
    required this.onEnterMfa,
    required this.onSyncActivities,
    required this.onSyncGear,
    required this.onSyncHealth,
    required this.onDisconnect,
  });

  final bool isLinked;
  final bool isBusy;
  final bool isMfaRequired;
  final Future<void> Function(String username, String password, bool isCn)
  onSignIn;
  final VoidCallback onEnterMfa;
  final VoidCallback onSyncActivities;
  final VoidCallback onSyncGear;
  final VoidCallback onSyncHealth;
  final VoidCallback onDisconnect;

  Future<void> _openSignInDialog(BuildContext context) async {
    final result = await showDialog<(String, String, bool)>(
      context: context,
      builder: (_) => const _GarminSignInDialog(),
    );
    if (result == null) return;
    await onSignIn(result.$1, result.$2, result.$3);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final badgeLabel = isMfaRequired
        ? 'MFA Required'
        : (isLinked ? 'Connected' : 'Not Connected');
    final badgeBg = isMfaRequired
        ? colors.tertiaryContainer
        : (isLinked ? colors.primaryContainer : colors.surfaceContainerHighest);
    final badgeFg = isMfaRequired
        ? colors.onTertiaryContainer
        : (isLinked ? colors.onPrimaryContainer : colors.onSurfaceVariant);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.watch_rounded),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Garmin Connect',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeLabel,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: badgeFg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              isLinked
                  ? 'Sync workouts, gear, and health metrics (up to 31 days at a time) from Garmin Connect.'
                  : 'Sign in with your Garmin Connect credentials to sync activities, gear, and health metrics.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (isMfaRequired) ...[
              const SizedBox(height: UIConstants.paddingCompact),
              Container(
                padding: const EdgeInsets.all(UIConstants.paddingCompact),
                decoration: BoxDecoration(
                  color: colors.tertiaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.security_rounded,
                      size: 18,
                      color: colors.onTertiaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Garmin Connect requested a verification code.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onTertiaryContainer,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: isBusy ? null : onEnterMfa,
                      child: const Text('Enter Code'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: UIConstants.paddingMedium),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!isLinked)
                  FilledButton.icon(
                    onPressed: isBusy ? null : () => _openSignInDialog(context),
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: const Text('Connect Garmin'),
                  )
                else ...[
                  FilledButton.tonalIcon(
                    onPressed: isBusy ? null : onSyncActivities,
                    icon: const Icon(Icons.sync_rounded, size: 18),
                    label: const Text('Sync Activities'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: isBusy ? null : onSyncGear,
                    icon: const Icon(Icons.pedal_bike_rounded, size: 18),
                    label: const Text('Sync Gear'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: isBusy ? null : onSyncHealth,
                    icon: const Icon(Icons.favorite_outline_rounded, size: 18),
                    label: const Text('Sync Health (31d)'),
                  ),
                  OutlinedButton(
                    onPressed: isBusy ? null : onDisconnect,
                    child: const Text('Disconnect'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _GarminSignInDialog extends StatefulWidget {
  const _GarminSignInDialog();

  @override
  State<_GarminSignInDialog> createState() => _GarminSignInDialogState();
}

class _GarminSignInDialogState extends State<_GarminSignInDialog> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isCn = false;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop((
      _usernameController.text.trim(),
      _passwordController.text,
      _isCn,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Connect Garmin'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _usernameController,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Garmin Email / Username',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Enter your Garmin email or username';
                  }
                  return null;
                },
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Password',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.isEmpty) {
                    return 'Enter your Garmin password';
                  }
                  return null;
                },
              ),
              const SizedBox(height: UIConstants.paddingCompact),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Garmin China (connect.garmin.cn)'),
                value: _isCn,
                onChanged: (value) => setState(() => _isCn = value),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Sign In')),
      ],
    );
  }
}

class _GarminMfaDialog extends StatefulWidget {
  const _GarminMfaDialog();

  @override
  State<_GarminMfaDialog> createState() => _GarminMfaDialogState();
}

class _GarminMfaDialogState extends State<_GarminMfaDialog> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(_codeController.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Garmin Verification Code'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _codeController,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
            labelText: 'MFA Code',
            hintText: '123456',
            border: OutlineInputBorder(),
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Enter the verification code sent by Garmin';
            }
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Verify')),
      ],
    );
  }
}
