import 'dart:async';

import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/import/controllers/bulk_import_controller.dart';
import 'package:endurain/features/import/models/import_models.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:endurain/shared/state/owned_controllers.dart';
import 'package:material_ui/material_ui.dart';

/// Bulk activity & Strava gear import screen.
class BulkImportScreen extends StatefulWidget {
  const BulkImportScreen({
    super.key,
    this.controller,
    this.createController,
  }) : assert(
         controller != null || createController != null,
         'Pass a controller or a factory for one.',
       );

  final BulkImportController? controller;
  final BulkImportController Function()? createController;

  @override
  State<BulkImportScreen> createState() => _BulkImportScreenState();
}

class _BulkImportScreenState extends State<BulkImportScreen>
    with OwnedControllers {
  late final BulkImportController _controller;

  @override
  void initState() {
    super.initState();
    _controller = registerController(
      widget.controller,
      () => widget.createController!(),
    );
    unawaited(_controller.load());
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _uploadArchive(BulkImportSource source) async {
    final ok = await _controller.pickAndUploadArchive(source);
    if (!mounted) return;
    if (ok && _controller.statusMessage != null) {
      _showSnack(_controller.statusMessage!);
    } else if (!ok && _controller.errorMessage != null) {
      _showSnack(_controller.errorMessage!);
    }
  }

  Future<void> _triggerFolder(BulkImportSource source) async {
    final ok = await _controller.triggerFolderImport(source);
    if (!mounted) return;
    if (ok && _controller.statusMessage != null) {
      _showSnack(_controller.statusMessage!);
    } else if (!ok && _controller.errorMessage != null) {
      _showSnack(_controller.errorMessage!);
    }
  }

  Future<void> _importGear(GearImportType type) async {
    final imported = await _controller.pickAndImportStravaGearCsv(type);
    if (!mounted) return;
    if (imported != null && _controller.statusMessage != null) {
      _showSnack(_controller.statusMessage!);
    } else if (imported == null && _controller.errorMessage != null) {
      _showSnack(_controller.errorMessage!);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveScaffold(
      title: 'Bulk Imports',
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          if (_controller.isLoading && _controller.activeJob == null) {
            return const Center(child: AdaptiveLoadingIndicator());
          }
          final actionsDisabled = _controller.isBusy || _controller.hasRunningJob;
          return RefreshIndicator(
            onRefresh: _controller.load,
            child: ListView(
              padding: readableContentPadding(context),
              children: [
                if (_controller.isUploading) ...[
                  _buildUploadInProgressCard(context),
                  const SizedBox(height: UIConstants.paddingStandard),
                ],
                if (_controller.errorMessage != null) ...[
                  _buildBanner(
                    context,
                    icon: Icons.error_outline_rounded,
                    message: _controller.errorMessage!,
                    isError: true,
                  ),
                  const SizedBox(height: UIConstants.paddingStandard),
                ] else if (_controller.statusMessage != null &&
                    _controller.activeJob == null) ...[
                  _buildBanner(
                    context,
                    icon: Icons.check_circle_outline_rounded,
                    message: _controller.statusMessage!,
                    isError: false,
                  ),
                  const SizedBox(height: UIConstants.paddingStandard),
                ],
                if (_controller.activeJob != null) ...[
                  _buildJobProgressCard(context, _controller.activeJob!),
                  const SizedBox(height: UIConstants.paddingStandard),
                ],
                _buildStravaCard(context, actionsDisabled),
                const SizedBox(height: UIConstants.paddingStandard),
                _buildGenericCard(context, actionsDisabled),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildUploadInProgressCard(BuildContext context) {
    final theme = Theme.of(context);
    final label = _controller.uploadingFilename != null
        ? 'Uploading ${_controller.uploadingFilename}…'
        : 'Starting bulk import…';
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }

  Widget _buildJobProgressCard(BuildContext context, BulkImportJob job) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final chipBg = job.isFailed
        ? colors.errorContainer
        : (job.hasPartialFailures
              ? colors.tertiaryContainer
              : (job.isSucceeded
                    ? colors.primaryContainer
                    : colors.secondaryContainer));
    final chipFg = job.isFailed
        ? colors.onErrorContainer
        : (job.hasPartialFailures
              ? colors.onTertiaryContainer
              : (job.isSucceeded
                    ? colors.onPrimaryContainer
                    : colors.onSecondaryContainer));

    final done = job.filesDone ?? 0;
    final failed = job.filesFailed ?? 0;
    final total = job.filesTotal;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  job.isFailed
                      ? Icons.error_outline_rounded
                      : (job.isSucceeded
                            ? Icons.check_circle_outline_rounded
                            : Icons.sync_rounded),
                  color: chipFg,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Import Job Progress',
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
                    color: chipBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    job.statusLabel,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: chipFg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            if (job.filename != null || job.importSource != null) ...[
              const SizedBox(height: 6),
              Text(
                [
                  if (job.filename != null) job.filename!,
                  if (job.importSource != null) 'Source: ${job.importSource}',
                ].join(' · '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: UIConstants.paddingMedium),
            LinearProgressIndicator(
              value: job.isTerminal ? (job.isSucceeded ? 1.0 : 0.0) : job.progress,
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                Text(
                  'Imported: $done',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Failed: $failed',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: failed > 0 ? colors.error : colors.onSurfaceVariant,
                    fontWeight: failed > 0 ? FontWeight.w600 : FontWeight.normal,
                  ),
                ),
                if (total != null)
                  Text(
                    'Total: $total',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            if (job.hasPartialFailures) ...[
              const SizedBox(height: UIConstants.paddingCompact),
              Text(
                '$done of ${total ?? job.filesProcessed} activities imported; '
                '$failed file${failed == 1 ? '' : 's'} could not be parsed.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onTertiaryContainer,
                ),
              ),
            ],
            if (job.isFailed && job.errorCode != null) ...[
              const SizedBox(height: UIConstants.paddingCompact),
              Text(
                'Error code: ${job.errorCode}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.error,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStravaCard(BuildContext context, bool actionsDisabled) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.archive_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Strava Export',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Import your full Strava data archive (.zip) or stage it in your '
              'server folder. You can also import bikes.csv and shoes.csv.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: UIConstants.paddingMedium),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: actionsDisabled
                      ? null
                      : () => _uploadArchive(BulkImportSource.strava),
                  icon: const Icon(Icons.upload_file_rounded, size: 18),
                  label: const Text('Pick Strava .zip'),
                ),
                FilledButton.tonalIcon(
                  onPressed: actionsDisabled
                      ? null
                      : () => _triggerFolder(BulkImportSource.strava),
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  label: const Text('Import from Server Folder'),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingMedium),
            const Divider(height: 1),
            const SizedBox(height: UIConstants.paddingMedium),
            Text(
              'Strava Gear CSV',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _controller.isImportingGear
                      ? null
                      : () => _importGear(GearImportType.bike),
                  icon: const Icon(Icons.directions_bike_rounded, size: 18),
                  label: const Text('Upload bikes.csv'),
                ),
                OutlinedButton.icon(
                  onPressed: _controller.isImportingGear
                      ? null
                      : () => _importGear(GearImportType.shoes),
                  icon: const Icon(Icons.directions_run_rounded, size: 18),
                  label: const Text('Upload shoes.csv'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGenericCard(BuildContext context, bool actionsDisabled) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.folder_zip_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Generic Bulk Import',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Upload a .zip archive containing .fit, .gpx, or .tcx workout '
              'files, or import files placed in your server bulk-import folder.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: UIConstants.paddingMedium),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: actionsDisabled
                      ? null
                      : () => _uploadArchive(BulkImportSource.generic),
                  icon: const Icon(Icons.upload_file_rounded, size: 18),
                  label: const Text('Pick .zip (.fit/.gpx/.tcx)'),
                ),
                FilledButton.tonalIcon(
                  onPressed: actionsDisabled
                      ? null
                      : () => _triggerFolder(BulkImportSource.generic),
                  icon: const Icon(Icons.folder_open_rounded, size: 18),
                  label: const Text('Import from Server Folder'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBanner(
    BuildContext context, {
    required IconData icon,
    required String message,
    required bool isError,
  }) {
    final colors = Theme.of(context).colorScheme;
    final bg = isError ? colors.errorContainer : colors.primaryContainer;
    final fg = isError ? colors.onErrorContainer : colors.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.all(UIConstants.paddingMedium),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: TextStyle(color: fg)),
          ),
        ],
      ),
    );
  }
}
