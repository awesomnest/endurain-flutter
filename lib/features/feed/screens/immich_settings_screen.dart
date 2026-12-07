import 'dart:async';

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/feed/controllers/immich_settings_controller.dart';
import 'package:endurain/features/feed/models/immich_models.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// Settings screen for configuring the zero-duplication Immich photo gallery
/// integration (`GET/PUT/DELETE /api/v1/immich/config`, `POST /api/v1/immich/test`).
class ImmichSettingsScreen extends StatefulWidget {
  const ImmichSettingsScreen({
    super.key,
    this.controller,
    this.createController,
  }) : assert(
         controller != null || createController != null,
         'Pass a controller or a factory for one.',
       );

  final ImmichSettingsController? controller;
  final ImmichSettingsController Function()? createController;

  @override
  State<ImmichSettingsScreen> createState() => _ImmichSettingsScreenState();
}

class _ImmichSettingsScreenState extends State<ImmichSettingsScreen>
    with OwnedControllers {
  late final ImmichSettingsController _controller;
  final TextEditingController _serverUrlController = TextEditingController();
  final TextEditingController _apiKeyController = TextEditingController();
  final TextEditingController _bufferController = TextEditingController(
    text: '60',
  );
  bool _enabled = true;
  bool _obscureApiKey = true;
  bool _hydratedFromConfig = false;

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
      onChanged: _syncFieldsFromLoadedConfig,
    );
    unawaited(_controller.load());
  }

  void _syncFieldsFromLoadedConfig() {
    if (_hydratedFromConfig || _controller.isLoading) {
      return;
    }
    _hydratedFromConfig = true;
    final config = _controller.config;
    _serverUrlController.text = config.serverUrl ?? '';
    _bufferController.text = '${config.timeBufferMinutes}';
    _enabled = config.configured ? config.enabled : true;
  }

  @override
  void dispose() {
    _serverUrlController.dispose();
    _apiKeyController.dispose();
    _bufferController.dispose();
    super.dispose();
  }

  int _parsedBuffer() => int.tryParse(_bufferController.text.trim()) ?? 60;

  Future<void> _handleTest() async {
    await _controller.testConnection(
      serverUrl: _serverUrlController.text,
      apiKey: _apiKeyController.text,
    );
  }

  Future<void> _handleSave() async {
    final saved = await _controller.save(
      serverUrl: _serverUrlController.text,
      apiKey: _apiKeyController.text,
      enabled: _enabled,
      timeBufferMinutes: _parsedBuffer(),
    );
    if (saved && mounted) {
      _apiKeyController.clear();
    }
  }

  Future<void> _handleDisconnect() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Disconnect Immich'),
        content: const Text(
          'Remove your Immich server URL and API key? Photos already saved to '
          'Endurain activities will not be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    final disconnected = await _controller.disconnect();
    if (disconnected && mounted) {
      _serverUrlController.clear();
      _apiKeyController.clear();
      _bufferController.text = '60';
      setState(() => _enabled = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final brand = BrandColors.of(context);
        final config = _controller.config;
        final testResult = _controller.testResult;

        return AdaptiveScaffold(
          title: 'Immich Photos',
          body: _controller.isLoading
              ? const Center(child: AdaptiveLoadingIndicator())
              : ListView(
                  padding: readableContentPadding(context),
                  children: [
                    Material(
                      color: theme.cardColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppThemeTokens.radiusCard,
                        ),
                        side: BorderSide(color: brand.hairline),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: const EdgeInsets.all(
                          UIConstants.paddingStandard,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Connect your self-hosted Immich library to '
                              'automatically display photos taken during each '
                              'activity without duplicating files.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: UIConstants.paddingStandard),
                            TextField(
                              key: const ValueKey<String>(
                                'immich-server-url-field',
                              ),
                              controller: _serverUrlController,
                              enabled: !_controller.isBusy,
                              keyboardType: TextInputType.url,
                              autocorrect: false,
                              decoration: const InputDecoration(
                                labelText: 'Immich Server URL',
                                hintText: 'https://photos.example.com',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: UIConstants.paddingMedium),
                            TextField(
                              key: const ValueKey<String>(
                                'immich-api-key-field',
                              ),
                              controller: _apiKeyController,
                              enabled: !_controller.isBusy,
                              obscureText: _obscureApiKey,
                              autocorrect: false,
                              decoration: InputDecoration(
                                labelText: 'Immich API Key',
                                hintText: config.hasApiKey
                                    ? 'Leave blank to keep saved API key'
                                    : 'Paste your Immich API key',
                                border: const OutlineInputBorder(),
                                suffixIcon: IconButton(
                                  tooltip: _obscureApiKey
                                      ? 'Show API key'
                                      : 'Hide API key',
                                  icon: Icon(
                                    _obscureApiKey
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                  onPressed: () => setState(
                                    () => _obscureApiKey = !_obscureApiKey,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: UIConstants.paddingMedium),
                            TextField(
                              key: const ValueKey<String>(
                                'immich-time-buffer-field',
                              ),
                              controller: _bufferController,
                              enabled: !_controller.isBusy,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Time Buffer (± minutes)',
                                helperText:
                                    'Match photos taken within this many minutes '
                                    'before start and after finish',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: UIConstants.paddingSmall),
                            AdaptiveSwitchListTile(
                              title: 'Enable Immich Gallery',
                              subtitle: 'Show matching Immich photos on activity pages',
                              value: _enabled,
                              onChanged: _controller.isBusy
                                  ? null
                                  : (value) => setState(() => _enabled = value),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (_controller.errorMessage != null) ...[
                      const SizedBox(height: UIConstants.paddingMedium),
                      _StatusBanner(
                        message: _controller.errorMessage!,
                        isError: true,
                      ),
                    ],
                    if (testResult != null && testResult.ok) ...[
                      const SizedBox(height: UIConstants.paddingMedium),
                      _StatusBanner(
                        message: _formatTestSuccess(testResult),
                        isError: false,
                      ),
                    ],
                    if (_controller.statusMessage != null) ...[
                      const SizedBox(height: UIConstants.paddingMedium),
                      _StatusBanner(
                        message: _controller.statusMessage!,
                        isError: false,
                      ),
                    ],
                    const SizedBox(height: UIConstants.paddingStandard),
                    OutlinedButton.icon(
                      key: const ValueKey<String>('immich-test-button'),
                      onPressed: _controller.isBusy ? null : _handleTest,
                      icon: _controller.isTesting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: AdaptiveLoadingIndicator(),
                            )
                          : const Icon(Icons.wifi_tethering_rounded),
                      label: const Text('Test Connection'),
                    ),
                    const SizedBox(height: UIConstants.paddingMedium),
                    AdaptiveButton(
                      key: const ValueKey<String>('immich-save-button'),
                      label: 'Save Settings',
                      expand: true,
                      icon: _controller.isSaving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: AdaptiveLoadingIndicator(),
                            )
                          : null,
                      onPressed: _controller.isBusy ? null : _handleSave,
                    ),
                    if (config.configured) ...[
                      const SizedBox(height: UIConstants.paddingMedium),
                      OutlinedButton.icon(
                        key: const ValueKey<String>('immich-disconnect-button'),
                        onPressed: _controller.isBusy
                            ? null
                            : _handleDisconnect,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.colorScheme.error,
                          side: BorderSide(color: theme.colorScheme.error),
                        ),
                        icon: _controller.isDisconnecting
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: AdaptiveLoadingIndicator(),
                              )
                            : const Icon(Icons.link_off_rounded),
                        label: const Text('Disconnect Immich'),
                      ),
                    ],
                    const SizedBox(height: UIConstants.paddingLarge),
                  ],
                ),
        );
      },
    );
  }

  static String _formatTestSuccess(ImmichTestResult result) {
    final userName = result.immichUserName;
    final email = result.immichEmail;
    final identity = <String>[
      if (userName != null && userName.isNotEmpty) userName,
      if (email != null && email.isNotEmpty) '($email)',
    ].join(' ');
    if (identity.isNotEmpty) {
      return 'Connected to Immich as $identity';
    }
    return result.message ?? 'Connected to Immich successfully.';
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brand = BrandColors.of(context);
    final bg = isError
        ? theme.colorScheme.errorContainer
        : brand.goal.withValues(alpha: 0.14);
    final fg = isError ? theme.colorScheme.onErrorContainer : brand.goal;
    return Container(
      padding: const EdgeInsets.all(UIConstants.paddingMedium),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_outline,
            size: 18,
            color: fg,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
  }
}
