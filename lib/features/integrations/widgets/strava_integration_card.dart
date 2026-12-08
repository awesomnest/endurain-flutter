import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/integrations/models/integration_models.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Card displaying Strava integration status and actions (Configure Client ID &
/// Secret with Step-Up, Connect Strava OAuth, Sync Activities, Sync Gear, and
/// Disconnect with Step-Up).
class StravaIntegrationCard extends StatelessWidget {
  const StravaIntegrationCard({
    super.key,
    required this.overview,
    required this.isBusy,
    required this.initialClientId,
    required this.onConfigureClient,
    required this.onConnect,
    required this.onSyncActivities,
    required this.onSyncGear,
    required this.onDisconnect,
  });

  final IntegrationOverview overview;
  final bool isBusy;
  final int? initialClientId;
  final Future<void> Function(int clientId, String clientSecret)
  onConfigureClient;
  final Future<void> Function(int clientId) onConnect;
  final VoidCallback onSyncActivities;
  final VoidCallback onSyncGear;
  final VoidCallback onDisconnect;

  Future<void> _openClientDialog(BuildContext context) async {
    final result = await showDialog<(int, String)>(
      context: context,
      builder: (_) => _StravaClientDialog(initialClientId: initialClientId),
    );
    if (result == null) return;
    await onConfigureClient(result.$1, result.$2);
  }

  Future<void> _openConnectFlow(BuildContext context) async {
    if (initialClientId != null && initialClientId! > 0) {
      await onConnect(initialClientId!);
      return;
    }
    final clientId = await showDialog<int>(
      context: context,
      builder: (_) => const _StravaClientIdPromptDialog(),
    );
    if (clientId == null) return;
    await onConnect(clientId);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dateFmt = DateFormat('yyyy-MM-dd');

    final linked = overview.isStravaLinked;
    final revoked = overview.isStravaRevoked;
    final badgeLabel = revoked
        ? 'Access Revoked'
        : (linked ? 'Connected' : 'Not Connected');
    final badgeBg = revoked
        ? colors.errorContainer
        : (linked ? colors.primaryContainer : colors.surfaceContainerHighest);
    final badgeFg = revoked
        ? colors.onErrorContainer
        : (linked ? colors.onPrimaryContainer : colors.onSurfaceVariant);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.directions_run_rounded),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Strava',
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
              linked
                  ? 'Sync activities and gear from your linked Strava account.'
                  : 'Configure your Strava API application, then authorize '
                        'read-only access in your browser.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (revoked) ...[
              const SizedBox(height: UIConstants.paddingCompact),
              Text(
                overview.stravaDataDeletionAt != null
                    ? 'Strava access was revoked. Re-link before '
                          '${dateFmt.format(overview.stravaDataDeletionAt!.toLocal())} '
                          'to keep Strava-synced activities.'
                    : 'Strava access was revoked. Re-link to resume syncing.',
                style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
              ),
            ],
            const SizedBox(height: UIConstants.paddingMedium),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: isBusy ? null : () => _openClientDialog(context),
                  icon: const Icon(Icons.vpn_key_outlined, size: 18),
                  label: const Text('Configure Client'),
                ),
                if (!linked || revoked)
                  FilledButton.icon(
                    onPressed: isBusy ? null : () => _openConnectFlow(context),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: Text(revoked ? 'Reconnect Strava' : 'Connect Strava'),
                  ),
                if (linked) ...[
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

class _StravaClientDialog extends StatefulWidget {
  const _StravaClientDialog({this.initialClientId});

  final int? initialClientId;

  @override
  State<_StravaClientDialog> createState() => _StravaClientDialogState();
}

class _StravaClientDialogState extends State<_StravaClientDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _clientIdController;
  final _clientSecretController = TextEditingController();
  bool _obscureSecret = true;

  @override
  void initState() {
    super.initState();
    _clientIdController = TextEditingController(
      text: widget.initialClientId != null ? '${widget.initialClientId}' : '',
    );
  }

  @override
  void dispose() {
    _clientIdController.dispose();
    _clientSecretController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final parsedId = int.parse(_clientIdController.text.trim());
    Navigator.of(context).pop((parsedId, _clientSecretController.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Strava API Credentials'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _clientIdController,
                autofocus: true,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Client ID (numeric)',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final parsed = int.tryParse(value?.trim() ?? '');
                  if (parsed == null || parsed <= 0) {
                    return 'Enter a valid numeric Strava Client ID';
                  }
                  return null;
                },
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              TextFormField(
                controller: _clientSecretController,
                obscureText: _obscureSecret,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Client Secret',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureSecret
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _obscureSecret = !_obscureSecret),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Enter your Strava Client Secret';
                  }
                  return null;
                },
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
        FilledButton(onPressed: _submit, child: const Text('Continue')),
      ],
    );
  }
}

class _StravaClientIdPromptDialog extends StatefulWidget {
  const _StravaClientIdPromptDialog();

  @override
  State<_StravaClientIdPromptDialog> createState() =>
      _StravaClientIdPromptDialogState();
}

class _StravaClientIdPromptDialogState
    extends State<_StravaClientIdPromptDialog> {
  final _formKey = GlobalKey<FormState>();
  final _clientIdController = TextEditingController();

  @override
  void dispose() {
    _clientIdController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(int.parse(_clientIdController.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Connect Strava'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _clientIdController,
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
            labelText: 'Strava Client ID',
            hintText: '123456',
            border: OutlineInputBorder(),
          ),
          validator: (value) {
            final parsed = int.tryParse(value?.trim() ?? '');
            if (parsed == null || parsed <= 0) {
              return 'Enter your numeric Strava Client ID';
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
        FilledButton(onPressed: _submit, child: const Text('Authorize')),
      ],
    );
  }
}
