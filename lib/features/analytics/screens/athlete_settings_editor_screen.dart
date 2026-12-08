import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/athlete_settings_draft.dart';
import 'package:endurain/features/analytics/models/athlete_settings_record.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/features/analytics/widgets/athlete_zones_editor_section.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/layout/readable_content.dart';
import 'package:material_ui/material_ui.dart';

export 'package:endurain/features/analytics/models/athlete_settings_draft.dart'
    show AthleteSettingsDraft;

/// Full-screen scrollable editor for effective-dated athlete thresholds
/// (Max HR, Resting HR, LTHR, FTP, Running Threshold Pace, Weight) and custom
/// HR / Power / Pace training zones.
class AthleteSettingsEditorScreen extends StatefulWidget {
  const AthleteSettingsEditorScreen({
    super.key,
    required this.existing,
    required this.onSave,
  });

  final AthleteSettingsRecord? existing;
  final Future<bool> Function(AthleteSettingsDraft draft) onSave;

  @override
  State<AthleteSettingsEditorScreen> createState() =>
      _AthleteSettingsEditorScreenState();
}

class _AthleteSettingsEditorScreenState
    extends State<AthleteSettingsEditorScreen> {
  late final TextEditingController _dateController;
  late final TextEditingController _maxHrController;
  late final TextEditingController _restingHrController;
  late final TextEditingController _lthrController;
  late final TextEditingController _ftpController;
  late final TextEditingController _paceController;
  late final TextEditingController _weightController;

  AthleteZoneEditorTab _zoneTab = AthleteZoneEditorTab.hr;
  List<EditableZoneRow> _hrRows = <EditableZoneRow>[];
  List<EditableZoneRow> _powerRows = <EditableZoneRow>[];
  List<EditableZoneRow> _paceRows = <EditableZoneRow>[];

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
      text: existing?.runningThresholdPaceSecKm != null
          ? formatPaceInputMmSs(existing!.runningThresholdPaceSecKm!.toDouble())
          : '',
    );
    _weightController = TextEditingController(
      text: existing?.weightKg?.toString() ?? '',
    );

    if (existing?.hrZones != null) {
      _hrRows = _rowsFromModels(existing!.hrZones!, isPace: false);
    }
    if (existing?.powerZones != null) {
      _powerRows = _rowsFromModels(existing!.powerZones!, isPace: false);
    }
    if (existing?.paceZones != null) {
      _paceRows = _rowsFromModels(existing!.paceZones!, isPace: true);
    }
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
    _disposeRows(_hrRows);
    _disposeRows(_powerRows);
    _disposeRows(_paceRows);
    super.dispose();
  }

  List<EditableZoneRow> _rowsFromModels(
    List<ZoneBoundModel> models, {
    required bool isPace,
  }) => <EditableZoneRow>[
    for (final m in models) EditableZoneRow.fromModel(m, isPace: isPace),
  ];

  void _disposeRows(List<EditableZoneRow> rows) {
    for (final row in rows) {
      row.dispose();
    }
  }

  Future<void> _pickDate() async {
    final parsed = DateTime.tryParse(_dateController.text.trim());
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: parsed ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _dateController.text = formatAnalyticsDate(picked));
    }
  }

  void _autoFillHrZones() {
    final maxHr = int.tryParse(_maxHrController.text.trim());
    final restingHr = int.tryParse(_restingHrController.text.trim());
    if (maxHr == null || maxHr < 100 || maxHr > 250) {
      setState(
        () => _validationError =
            'Enter a valid Max HR (100–250 bpm) before auto-filling HR zones.',
      );
      return;
    }
    if (restingHr == null ||
        restingHr < 25 ||
        restingHr > 150 ||
        restingHr >= maxHr) {
      setState(
        () => _validationError = 'Enter a valid Resting HR lower than Max HR before auto-filling HR zones.',
      );
      return;
    }
    final lthr = int.tryParse(_lthrController.text.trim());
    final zones = defaultHrZones(maxHr, restingHr, lthr: lthr);
    setState(() {
      _validationError = null;
      _disposeRows(_hrRows);
      _hrRows = _rowsFromModels(zones, isPace: false);
    });
  }

  void _autoFillPowerZones() {
    final ftp = int.tryParse(_ftpController.text.trim());
    if (ftp == null || ftp < 50 || ftp > 1000) {
      setState(
        () => _validationError =
            'Enter a valid FTP (50–1000 W) before auto-filling Power zones.',
      );
      return;
    }
    final zones = defaultPowerZones(ftp);
    setState(() {
      _validationError = null;
      _disposeRows(_powerRows);
      _powerRows = _rowsFromModels(zones, isPace: false);
    });
  }

  void _autoFillPaceZones() {
    final paceSec = parsePaceInputSecPerKm(_paceController.text);
    if (paceSec == null || paceSec < 120 || paceSec > 900) {
      setState(
        () => _validationError = 'Enter a valid Running Threshold Pace (e.g. 4:15 or 255) before auto-filling Pace zones.',
      );
      return;
    }
    final zones = defaultPaceZones(paceSec);
    setState(() {
      _validationError = null;
      _disposeRows(_paceRows);
      _paceRows = _rowsFromModels(zones, isPace: true);
    });
  }

  List<RawZoneBoundInput> _rawInputs(List<EditableZoneRow> rows) => [
    for (final row in rows)
      RawZoneBoundInput(
        name: row.name,
        minText: row.minController.text,
        maxText: row.maxController.text,
      ),
  ];

  Future<void> _submit() async {
    final result = validateAthleteSettingsInput(
      effectiveFromText: _dateController.text,
      maxHrText: _maxHrController.text,
      restingHrText: _restingHrController.text,
      lthrText: _lthrController.text,
      ftpText: _ftpController.text,
      paceText: _paceController.text,
      weightText: _weightController.text,
      hrZoneInputs: _rawInputs(_hrRows),
      powerZoneInputs: _rawInputs(_powerRows),
      paceZoneInputs: _rawInputs(_paceRows),
    );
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
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _submitting = false;
        _validationError = 'Could not save athlete settings. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final brand = BrandColors.of(context);
    final errorColor = Theme.of(context).colorScheme.error;

    return AdaptiveScaffold(
      title: isEdit ? 'Edit Athlete Settings' : 'Add Athlete Settings',
      actions: [
        TextButton(
          key: const ValueKey<String>('athlete-settings-save-button'),
          onPressed: _submitting ? null : () => unawaited(_submit()),
          child: Text(_submitting ? 'Saving...' : 'Save'),
        ),
      ],
      body: ListView(
        padding: readableContentPadding(context),
        children: [
          if (_validationError != null) ...[
            Container(
              padding: const EdgeInsets.all(UIConstants.paddingMedium),
              decoration: BoxDecoration(
                color: errorColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppThemeTokens.radiusInput),
                border: Border.all(color: errorColor.withValues(alpha: 0.45)),
              ),
              child: Text(
                _validationError!,
                style: TextStyle(
                  fontSize: AppThemeTokens.fontSizeCaption,
                  color: errorColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: UIConstants.paddingMedium),
          ],
          _buildThresholdsCard(context, brand),
          const SizedBox(height: UIConstants.paddingMedium),
          AthleteZonesEditorSection(
            selectedTab: _zoneTab,
            onTabChanged: (next) => setState(() => _zoneTab = next),
            hrRows: _hrRows,
            powerRows: _powerRows,
            paceRows: _paceRows,
            onAutoFillHr: _autoFillHrZones,
            onAutoFillPower: _autoFillPowerZones,
            onAutoFillPace: _autoFillPaceZones,
            onClearHr: () => setState(() {
              _disposeRows(_hrRows);
              _hrRows = <EditableZoneRow>[];
            }),
            onClearPower: () => setState(() {
              _disposeRows(_powerRows);
              _powerRows = <EditableZoneRow>[];
            }),
            onClearPace: () => setState(() {
              _disposeRows(_paceRows);
              _paceRows = <EditableZoneRow>[];
            }),
          ),
          const SizedBox(height: UIConstants.paddingStandard),
          AdaptiveButton(
            label: _submitting ? 'Saving...' : 'Save Athlete Settings',
            onPressed: _submitting ? null : () => unawaited(_submit()),
          ),
          const SizedBox(height: UIConstants.paddingLarge),
        ],
      ),
    );
  }

  Widget _buildThresholdsCard(BuildContext context, BrandColors brand) {
    return AnalyticsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Core Thresholds',
            style: TextStyle(
              fontSize: AppThemeTokens.fontSizeSection,
              fontWeight: FontWeight.w700,
              color: analyticsTextColor(context),
            ),
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: AdaptiveTextFormField(
                  key: const ValueKey<String>('athlete-settings-date-field'),
                  label: 'Effective From (YYYY-MM-DD)',
                  placeholder: '2026-01-01',
                  controller: _dateController,
                ),
              ),
              const SizedBox(width: UIConstants.paddingCompact),
              IconButton(
                key: const ValueKey<String>('athlete-settings-pick-date'),
                tooltip: 'Pick date',
                onPressed: _submitting ? null : () => unawaited(_pickDate()),
                icon: AdaptiveIcon(
                  materialIcon: Icons.calendar_today_outlined,
                  cupertinoIcon: CupertinoIcons.calendar,
                  color: brand.brand,
                ),
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Row(
            children: [
              Expanded(
                child: AdaptiveTextFormField(
                  key: const ValueKey<String>('athlete-settings-maxhr-field'),
                  label: 'Max HR (bpm)',
                  placeholder: '190',
                  controller: _maxHrController,
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: UIConstants.paddingCompact),
              Expanded(
                child: AdaptiveTextFormField(
                  key: const ValueKey<String>(
                    'athlete-settings-restinghr-field',
                  ),
                  label: 'Resting HR (bpm)',
                  placeholder: '52',
                  controller: _restingHrController,
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Row(
            children: [
              Expanded(
                child: AdaptiveTextFormField(
                  key: const ValueKey<String>('athlete-settings-lthr-field'),
                  label: 'LTHR (bpm)',
                  placeholder: '172',
                  controller: _lthrController,
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: UIConstants.paddingCompact),
              Expanded(
                child: AdaptiveTextFormField(
                  key: const ValueKey<String>('athlete-settings-ftp-field'),
                  label: 'FTP (Watts)',
                  placeholder: '260',
                  controller: _ftpController,
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          const SizedBox(height: UIConstants.paddingCompact),
          Row(
            children: [
              Expanded(
                child: AdaptiveTextFormField(
                  key: const ValueKey<String>('athlete-settings-pace-field'),
                  label: 'Threshold Pace (mm:ss /km)',
                  placeholder: '4:15 or 255',
                  controller: _paceController,
                ),
              ),
              const SizedBox(width: UIConstants.paddingCompact),
              Expanded(
                child: AdaptiveTextFormField(
                  key: const ValueKey<String>('athlete-settings-weight-field'),
                  label: 'Weight (kg)',
                  placeholder: '70.5',
                  controller: _weightController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
