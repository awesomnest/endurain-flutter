import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/integrations/services/integrations_service.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Prompts the user to pick an inclusive `[start, end]` date range for syncing
/// provider activities or health data.
///
/// When [maxDays] is provided (e.g. `31` for Garmin Connect health sync), the
/// dialog validates the inclusive day span before allowing confirmation.
Future<DateTimeRange?> showSyncDateRangeSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  int? maxDays,
  int defaultLookbackDays = 7,
}) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final clampedLookback = maxDays != null && defaultLookbackDays >= maxDays
      ? maxDays - 1
      : defaultLookbackDays;
  final initialStart = today.subtract(Duration(days: clampedLookback));
  return showDialog<DateTimeRange>(
    context: context,
    builder: (_) => _SyncDateRangeDialog(
      title: title,
      subtitle: subtitle,
      initialStart: initialStart,
      initialEnd: today,
      maxDays: maxDays,
    ),
  );
}

class _SyncDateRangeDialog extends StatefulWidget {
  const _SyncDateRangeDialog({
    required this.title,
    required this.initialStart,
    required this.initialEnd,
    this.subtitle,
    this.maxDays,
  });

  final String title;
  final String? subtitle;
  final DateTime initialStart;
  final DateTime initialEnd;
  final int? maxDays;

  @override
  State<_SyncDateRangeDialog> createState() => _SyncDateRangeDialogState();
}

class _SyncDateRangeDialogState extends State<_SyncDateRangeDialog> {
  static final DateFormat _dateFormat = DateFormat('yyyy-MM-dd');

  late DateTime _startDate;
  late DateTime _endDate;
  late DateTime _today;

  @override
  void initState() {
    super.initState();
    _startDate = widget.initialStart;
    _endDate = widget.initialEnd;
    final now = DateTime.now();
    _today = DateTime(now.year, now.month, now.day);
  }

  int get _selectedDays =>
      IntegrationsService.inclusiveDayCount(_startDate, _endDate);

  String? get _validationError {
    if (_selectedDays < 1) {
      return 'End date must be on or after start date.';
    }
    final maxDays = widget.maxDays;
    if (maxDays != null && _selectedDays > maxDays) {
      return 'Range is $_selectedDays days; maximum allowed is $maxDays days.';
    }
    return null;
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2005),
      lastDate: _today,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startDate = DateTime(picked.year, picked.month, picked.day);
    });
  }

  Future<void> _pickEndDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _endDate,
      firstDate: DateTime(2005),
      lastDate: _today,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _endDate = DateTime(picked.year, picked.month, picked.day);
    });
  }

  void _applyPresetDays(int days) {
    final safeDays = widget.maxDays != null && days > widget.maxDays!
        ? widget.maxDays!
        : days;
    setState(() {
      _endDate = _today;
      _startDate = _today.subtract(Duration(days: safeDays - 1));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = _validationError;

    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
              Text(widget.subtitle!, style: theme.textTheme.bodyMedium),
              const SizedBox(height: UIConstants.paddingMedium),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: const Text('7 days'),
                  onPressed: () => _applyPresetDays(7),
                ),
                ActionChip(
                  label: const Text('14 days'),
                  onPressed: () => _applyPresetDays(14),
                ),
                ActionChip(
                  label: Text(widget.maxDays == 31 ? '31 days' : '30 days'),
                  onPressed: () =>
                      _applyPresetDays(widget.maxDays == 31 ? 31 : 30),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingMedium),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today_rounded),
              title: const Text('Start date'),
              subtitle: Text(_dateFormat.format(_startDate)),
              trailing: const Icon(Icons.edit_outlined, size: 18),
              onTap: _pickStartDate,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_rounded),
              title: const Text('End date'),
              subtitle: Text(_dateFormat.format(_endDate)),
              trailing: const Icon(Icons.edit_outlined, size: 18),
              onTap: _pickEndDate,
            ),
            if (error != null) ...[
              const SizedBox(height: UIConstants.paddingCompact),
              Text(
                error,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ] else ...[
              const SizedBox(height: UIConstants.paddingCompact),
              Text(
                '$_selectedDays day${_selectedDays == 1 ? '' : 's'} selected'
                '${widget.maxDays != null ? ' (max ${widget.maxDays})' : ''}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: error != null
              ? null
              : () => Navigator.of(
                  context,
                ).pop(DateTimeRange(start: _startDate, end: _endDate)),
          child: const Text('Start Sync'),
        ),
      ],
    );
  }
}
