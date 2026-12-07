import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/features/analytics/models/athlete_settings_record.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Validated values entered in [AthleteSettingsEditorDialog].
class AthleteSettingsDraft {
  const AthleteSettingsDraft({
    required this.effectiveFrom,
    required this.maxHr,
    required this.restingHr,
    required this.lthr,
    required this.ftpWatts,
    required this.runningThresholdPaceSecKm,
    required this.weightKg,
  });

  final String effectiveFrom;
  final int maxHr;
  final int restingHr;
  final int? lthr;
  final int? ftpWatts;
  final int? runningThresholdPaceSecKm;
  final double? weightKg;
}

/// Modal dialog for adding or editing an effective-dated athlete threshold
/// profile.
class AthleteSettingsEditorDialog extends StatefulWidget {
  const AthleteSettingsEditorDialog({
    super.key,
    required this.existing,
    required this.onSave,
  });

  final AthleteSettingsRecord? existing;
  final Future<bool> Function(AthleteSettingsDraft draft) onSave;

  @override
  State<AthleteSettingsEditorDialog> createState() =>
      _AthleteSettingsEditorDialogState();
}

class _AthleteSettingsEditorDialogState
    extends State<AthleteSettingsEditorDialog> {
  static final RegExp _isoDatePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  late final TextEditingController _dateController;
  late final TextEditingController _maxHrController;
  late final TextEditingController _restingHrController;
  late final TextEditingController _lthrController;
  late final TextEditingController _ftpController;
  late final TextEditingController _paceController;
  late final TextEditingController _weightController;

  bool _submitting = false;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _dateController = TextEditingController(
      text: existing?.effectiveFrom ?? formatAnalyticsDate(DateTime.now()),
    );
    _maxHrController = TextEditingController(
      text: existing?.maxHr.toString() ?? '',
    );
    _restingHrController = TextEditingController(
      text: existing?.restingHr.toString() ?? '',
    );
    _lthrController = TextEditingController(
      text: existing?.lthr?.toString() ?? '',
    );
    _ftpController = TextEditingController(
      text: existing?.ftpWatts?.toString() ?? '',
    );
    _paceController = TextEditingController(
      text: existing?.runningThresholdPaceSecKm?.toString() ?? '',
    );
    _weightController = TextEditingController(
      text: existing?.weightKg?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _dateController.dispose();
    _maxHrController.dispose();
    _restingHrController.dispose();
    _lthrController.dispose();
    _ftpController.dispose();
    _paceController.dispose();
    _weightController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final result = _parseAndValidate();
    if (result.error != null) {
      setState(() => _validationError = result.error);
      return;
    }

    setState(() {
      _submitting = true;
      _validationError = null;
    });
    final saved = await widget.onSave(result.draft!);
    if (!mounted) return;
    if (saved) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _submitting = false;
        _validationError = 'Could not save athlete settings. Please try again.';
      });
    }
  }

  ({String? error, AthleteSettingsDraft? draft}) _parseAndValidate() {
    final effectiveFrom = _dateController.text.trim();
    if (!_isoDatePattern.hasMatch(effectiveFrom) ||
        DateTime.tryParse(effectiveFrom) == null) {
      return (error: 'Use YYYY-MM-DD for Effective From.', draft: null);
    }

    final maxHr = int.tryParse(_maxHrController.text.trim());
    if (maxHr == null || maxHr < 100 || maxHr > 250) {
      return (error: 'Max HR must be between 100 and 250 bpm.', draft: null);
    }

    final restingHr = int.tryParse(_restingHrController.text.trim());
    if (restingHr == null || restingHr < 25 || restingHr > 150) {
      return (error: 'Resting HR must be between 25 and 150 bpm.', draft: null);
    }
    if (restingHr >= maxHr) {
      return (error: 'Resting HR must be lower than Max HR.', draft: null);
    }

    final lthrText = _lthrController.text.trim();
    final lthr = lthrText.isEmpty ? null : int.tryParse(lthrText);
    if (lthrText.isNotEmpty &&
        (lthr == null ||
            lthr < 80 ||
            lthr > 240 ||
            lthr <= restingHr ||
            lthr > maxHr)) {
      return (
        error: 'LTHR must be between Resting HR and Max HR (80-240 bpm).',
        draft: null,
      );
    }

    final ftpText = _ftpController.text.trim();
    final ftpWatts = ftpText.isEmpty ? null : int.tryParse(ftpText);
    if (ftpText.isNotEmpty &&
        (ftpWatts == null || ftpWatts < 50 || ftpWatts > 1000)) {
      return (error: 'FTP must be between 50 and 1000 W.', draft: null);
    }

    final paceText = _paceController.text.trim();
    final paceSecKm = paceText.isEmpty ? null : _parsePaceSeconds(paceText);
    if (paceText.isNotEmpty &&
        (paceSecKm == null || paceSecKm < 120 || paceSecKm > 900)) {
      return (
        error: 'Threshold pace must be 120-900 sec/km (or M:SS like 4:15).',
        draft: null,
      );
    }

    final weightText = _weightController.text.trim();
    final weightKg = weightText.isEmpty ? null : double.tryParse(weightText);
    if (weightText.isNotEmpty &&
        (weightKg == null || weightKg < 20.0 || weightKg > 300.0)) {
      return (error: 'Weight must be between 20 and 300 kg.', draft: null);
    }

    return (
      error: null,
      draft: AthleteSettingsDraft(
        effectiveFrom: effectiveFrom,
        maxHr: maxHr,
        restingHr: restingHr,
        lthr: lthr,
        ftpWatts: ftpWatts,
        runningThresholdPaceSecKm: paceSecKm,
        weightKg: weightKg,
      ),
    );
  }

  static int? _parsePaceSeconds(String raw) {
    final direct = int.tryParse(raw);
    if (direct != null) return direct;
    final parts = raw.split(':');
    if (parts.length != 2) return null;
    final minutes = int.tryParse(parts[0]);
    final seconds = int.tryParse(parts[1]);
    if (minutes == null ||
        seconds == null ||
        minutes < 0 ||
        seconds < 0 ||
        seconds >= 60) {
      return null;
    }
    return minutes * 60 + seconds;
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    return AlertDialog(
      title: Text(isEdit ? 'Edit Athlete Settings' : 'Add Athlete Settings'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_validationError != null) ...[
              Text(
                _validationError!,
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeCaption,
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: UIConstants.paddingCompact),
            ],
            AdaptiveTextFormField(
              key: const ValueKey<String>('athlete-settings-date-field'),
              label: 'Effective From (YYYY-MM-DD)',
              placeholder: '2026-01-01',
              controller: _dateController,
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            AdaptiveTextFormField(
              key: const ValueKey<String>('athlete-settings-maxhr-field'),
              label: 'Max HR (bpm)',
              placeholder: '190',
              controller: _maxHrController,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            AdaptiveTextFormField(
              key: const ValueKey<String>('athlete-settings-restinghr-field'),
              label: 'Resting HR (bpm)',
              placeholder: '52',
              controller: _restingHrController,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            AdaptiveTextFormField(
              key: const ValueKey<String>('athlete-settings-lthr-field'),
              label: 'LTHR (bpm, optional)',
              placeholder: '172',
              controller: _lthrController,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            AdaptiveTextFormField(
              key: const ValueKey<String>('athlete-settings-ftp-field'),
              label: 'FTP (watts, optional)',
              placeholder: '260',
              controller: _ftpController,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            AdaptiveTextFormField(
              key: const ValueKey<String>('athlete-settings-pace-field'),
              label: 'Threshold Pace (sec/km or M:SS)',
              placeholder: '255 or 4:15',
              controller: _paceController,
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            AdaptiveTextFormField(
              key: const ValueKey<String>('athlete-settings-weight-field'),
              label: 'Weight (kg, optional)',
              placeholder: '70.5',
              controller: _weightController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey<String>('athlete-settings-save-button'),
          onPressed: _submitting ? null : _submit,
          child: Text(_submitting ? 'Saving...' : 'Save'),
        ),
      ],
    );
  }
}
