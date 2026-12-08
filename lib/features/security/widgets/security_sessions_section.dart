import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/security/models/security_models.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Displays Active Sessions and Known Devices with revocation/forget actions.
class SecuritySessionsSection extends StatelessWidget {
  const SecuritySessionsSection({
    super.key,
    required this.sessions,
    required this.devices,
    required this.isBusy,
    required this.onRevokeSession,
    required this.onRevokeOtherSessions,
    required this.onForgetDevice,
    required this.onForgetOtherDevices,
  });

  final List<UserSessionItem> sessions;
  final List<KnownDeviceItem> devices;
  final bool isBusy;
  final ValueChanged<UserSessionItem> onRevokeSession;
  final VoidCallback onRevokeOtherSessions;
  final ValueChanged<KnownDeviceItem> onForgetDevice;
  final VoidCallback onForgetOtherDevices;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dateFmt = DateFormat('MMM d, HH:mm');
    final hasOtherSessions = sessions.any((s) => !s.isCurrent);
    final hasOtherDevices = devices.any((d) => !d.isCurrent);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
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
                        'Active Sessions (${sessions.length})',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (hasOtherSessions)
                      TextButton(
                        onPressed: isBusy ? null : onRevokeOtherSessions,
                        child: const Text('Sign out others'),
                      ),
                  ],
                ),
                const SizedBox(height: UIConstants.paddingCompact),
                if (sessions.isEmpty)
                  Text(
                    'No active sessions reported.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  )
                else
                  for (var i = 0; i < sessions.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        sessions[i].deviceType.toLowerCase().contains('mobile')
                            ? Icons.smartphone_rounded
                            : Icons.devices_outlined,
                      ),
                      title: Row(
                        children: [
                          Expanded(child: Text(sessions[i].displayLabel)),
                          if (sessions[i].isCurrent)
                            const _CurrentBadge(label: 'Current'),
                        ],
                      ),
                      subtitle: Text(
                        '${sessions[i].ipAddress} · Last active '
                        '${dateFmt.format(sessions[i].lastActivityAt.toLocal())}',
                      ),
                      trailing: sessions[i].isCurrent
                          ? null
                          : IconButton(
                              tooltip: 'Revoke session',
                              onPressed: isBusy
                                  ? null
                                  : () => onRevokeSession(sessions[i]),
                              icon: const Icon(Icons.logout_rounded),
                            ),
                    ),
                  ],
              ],
            ),
          ),
        ),
        const SizedBox(height: UIConstants.paddingStandard),
        Card(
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
                        'Known Devices (${devices.length})',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (hasOtherDevices)
                      TextButton(
                        onPressed: isBusy ? null : onForgetOtherDevices,
                        child: const Text('Forget others'),
                      ),
                  ],
                ),
                const SizedBox(height: UIConstants.paddingCompact),
                if (devices.isEmpty)
                  Text(
                    'No known devices registered.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  )
                else
                  for (var i = 0; i < devices.length; i++) ...[
                    if (i > 0) const Divider(height: 1),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.verified_user_outlined),
                      title: Row(
                        children: [
                          Expanded(child: Text(devices[i].displayLabel)),
                          if (devices[i].isCurrent)
                            const _CurrentBadge(label: 'This device'),
                        ],
                      ),
                      subtitle: Text(
                        'Last seen '
                        '${dateFmt.format(devices[i].lastSeenAt.toLocal())}',
                      ),
                      trailing: devices[i].isCurrent
                          ? null
                          : IconButton(
                              tooltip: 'Forget device',
                              onPressed: isBusy
                                  ? null
                                  : () => onForgetDevice(devices[i]),
                              icon: const Icon(Icons.delete_outline_rounded),
                            ),
                    ),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CurrentBadge extends StatelessWidget {
  const _CurrentBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: colors.onPrimaryContainer,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
