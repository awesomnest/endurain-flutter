import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/profile/models/profile_models.dart';
import 'package:material_ui/material_ui.dart';

/// Profile header showing the user's avatar, identity summary, photo upload /
/// removal controls, and pending email change verification banner.
class ProfileAvatarHeader extends StatelessWidget {
  const ProfileAvatarHeader({
    super.key,
    required this.profile,
    required this.isUploading,
    this.onChangePhoto,
    this.onRemovePhoto,
    this.onResendEmailChange,
    this.onCancelEmailChange,
  });

  final UserProfile profile;
  final bool isUploading;
  final VoidCallback? onChangePhoto;
  final VoidCallback? onRemovePhoto;
  final VoidCallback? onResendEmailChange;
  final VoidCallback? onCancelEmailChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasPhoto =
        profile.photoPath != null && profile.photoPath!.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(UIConstants.paddingStandard),
            child: Row(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    CircleAvatar(
                      radius: 34,
                      backgroundColor: colors.primaryContainer,
                      foregroundColor: colors.onPrimaryContainer,
                      backgroundImage: hasPhoto
                          ? NetworkImage(profile.photoPath!)
                          : null,
                      child: hasPhoto
                          ? null
                          : Text(
                              profile.initials,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                    if (isUploading)
                      const Positioned.fill(
                        child: CircularProgressIndicator(strokeWidth: 3),
                      ),
                  ],
                ),
                const SizedBox(width: UIConstants.paddingStandard),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.name.isNotEmpty
                            ? profile.name
                            : profile.username,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '@${profile.username}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        profile.email,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: UIConstants.paddingCompact),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (onChangePhoto != null)
                            OutlinedButton.icon(
                              onPressed: isUploading ? null : onChangePhoto,
                              icon: const Icon(
                                Icons.photo_camera_outlined,
                                size: 16,
                              ),
                              label: const Text('Change photo'),
                            ),
                          if (hasPhoto && onRemovePhoto != null)
                            TextButton(
                              onPressed: isUploading ? null : onRemovePhoto,
                              child: const Text('Remove'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (profile.pendingEmail != null &&
            profile.pendingEmail!.isNotEmpty) ...[
          const SizedBox(height: UIConstants.paddingMedium),
          Card(
            margin: EdgeInsets.zero,
            color: colors.secondaryContainer.withValues(alpha: 0.45),
            child: Padding(
              padding: const EdgeInsets.all(UIConstants.paddingMedium),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.mark_email_unread_outlined,
                        color: colors.onSecondaryContainer,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Pending email verification',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'A confirmation link was sent to ${profile.pendingEmail}.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: UIConstants.paddingCompact),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (onCancelEmailChange != null)
                        TextButton(
                          onPressed: onCancelEmailChange,
                          child: const Text('Cancel'),
                        ),
                      if (onResendEmailChange != null)
                        FilledButton.tonal(
                          onPressed: onResendEmailChange,
                          child: const Text('Resend'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
