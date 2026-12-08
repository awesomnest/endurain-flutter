import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/integrations/models/integration_models.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Card displaying Wahoo Cloud integration status and actions (Configure API
/// Client, Connect OAuth, Sync Date Range, and Disconnect).
class WahooIntegrationCard extends StatelessWidget {
  const WahooIntegrationCard({
    super.key,
    required this.status,
    required this.isBusy,
    required this.onConfigureClient,
    required this.onConnect,
    required this.onSyncActivities,
    required this.onDisconnect,
  });

  final WahooStatus status;
  final bool isBusy;
  final Future<void> Function(String clientId, String clientSecret)
  onConfigureClient;
  final VoidCallback onConnect;
  final VoidCallback onSyncActivities;
  final VoidCallback onDisconnect;

  Future<void> _openClientDialog(BuildContext context) async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _WahooClientDialog(),
    );
    if (result == null) return;
    await onConfigureClient(result.$1, result.$2);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dateFmt = DateFormat('yyyy-MM-dd HH:mm');

    final badgeLabel = status.linked
        ? 'Connected'
        : (status.clientConfigured ? 'Ready to Connect' : 'Not Configured');
    final badgeBg = status.linked
        ? colors.primaryContainer
        : (status.clientConfigured
              ? colors.secondaryContainer
              : colors.surfaceContainerHighest);
    final badgeFg = status.linked
        ? colors.onPrimaryContainer
        : (status.clientConfigured
              ? colors.onSecondaryContainer
              : colors.onSurfaceVariant);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.directions_bike_rounded),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Wahoo Cloud',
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
              status.linked
                  ? 'Workouts from Wahoo ELEMNT and SYSTM sync automatically.'
                  : 'Configure your Wahoo Developer API credentials, then '
                        'authorize via OAuth in your browser.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (status.linked &&
                (status.wahooUserId != null || status.lastSyncedAt != null)) ...[
              const SizedBox(height: 6),
              Text(
                [
                  if (status.wahooUserId != null)
                    'Athlete ID: ${status.wahooUserId}',
                  if (status.lastSyncedAt != null)
                    'Last sync: ${dateFmt.format(status.lastSyncedAt!.toLocal())}',
                ].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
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
                  label: Text(
                    status.clientConfigured
                        ? 'Update API Credentials'
                        : 'Configure Client',
                  ),
                ),
                if (!status.linked)
                  FilledButton.icon(
                    onPressed: isBusy || !status.clientConfigured
                        ? null
                        : onConnect,
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Connect Wahoo'),
                  )
                else ...[
                  FilledButton.tonalIcon(
                    onPressed: isBusy ? null : onSyncActivities,
                    icon: const Icon(Icons.sync_rounded, size: 18),
                    label: const Text('Sync Date Range'),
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

class _WahooClientDialog extends StatefulWidget {
  const _WahooClientDialog();

  @override
  State<_WahooClientDialog> createState() => _WahooClientDialogState();
}

class _WahooClientDialogState extends State<_WahooClientDialog> {
  final _formKey = GlobalKey<FormState>();
  final _clientIdController = TextEditingController();
  final _clientSecretController = TextEditingController();
  bool _obscureSecret = true;

  @override
  void dispose() {
    _clientIdController.dispose();
    _clientSecretController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop((
      _clientIdController.text.trim(),
      _clientSecretController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Wahoo API Credentials'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _clientIdController,
                autofocus: true,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Client ID',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Enter your Wahoo Client ID';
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
                    return 'Enter your Wahoo Client Secret';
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
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}
