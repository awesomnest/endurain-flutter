import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/profile/models/profile_models.dart';
import 'package:material_ui/material_ui.dart';

/// Editable profile details card covering personal info, units, currency,
/// first day of week, language, and timezone.
class ProfileDetailsForm extends StatefulWidget {
  const ProfileDetailsForm({
    super.key,
    required this.profile,
    required this.isSaving,
    required this.onSave,
  });

  final UserProfile profile;
  final bool isSaving;
  final ValueChanged<ProfileUpdateDraft> onSave;

  @override
  State<ProfileDetailsForm> createState() => _ProfileDetailsFormState();
}

class _ProfileDetailsFormState extends State<ProfileDetailsForm> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _cityController;
  late final TextEditingController _birthdateController;
  late final TextEditingController _heightController;
  late final TextEditingController _maxHrController;
  late final TextEditingController _timezoneController;

  late String _gender;
  late String _units;
  String? _weightUnits;
  late String _currency;
  late String _firstDayOfWeek;
  late String _language;

  @override
  void initState() {
    super.initState();
    final p = widget.profile;
    _nameController = TextEditingController(text: p.name);
    _cityController = TextEditingController(text: p.city ?? '');
    _birthdateController = TextEditingController(text: p.birthdate ?? '');
    _heightController = TextEditingController(
      text: p.height != null ? '${p.height}' : '',
    );
    _maxHrController = TextEditingController(
      text: p.maxHeartRate != null ? '${p.maxHeartRate}' : '',
    );
    _timezoneController = TextEditingController(text: p.timezone ?? '');
    _gender = p.gender;
    _units = p.units;
    _weightUnits = p.weightUnits;
    _currency = p.currency;
    _firstDayOfWeek = p.firstDayOfWeek;
    _language = p.preferredLanguage;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _cityController.dispose();
    _birthdateController.dispose();
    _heightController.dispose();
    _maxHrController.dispose();
    _timezoneController.dispose();
    super.dispose();
  }

  Future<void> _pickBirthdate() async {
    final current = DateTime.tryParse(_birthdateController.text.trim());
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime(1990, 1, 1),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) {
      final y = picked.year.toString().padLeft(4, '0');
      final m = picked.month.toString().padLeft(2, '0');
      final d = picked.day.toString().padLeft(2, '0');
      _birthdateController.text = '$y-$m-$d';
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final height = int.tryParse(_heightController.text.trim());
    final maxHr = int.tryParse(_maxHrController.text.trim());
    widget.onSave(
      ProfileUpdateDraft(
        name: _nameController.text,
        city: _cityController.text,
        birthdate: _birthdateController.text,
        preferredLanguage: _language,
        gender: _gender,
        units: _units,
        weightUnits: _weightUnits,
        height: height,
        maxHeartRate: maxHr,
        firstDayOfWeek: _firstDayOfWeek,
        currency: _currency,
        timezone: _timezoneController.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final languageItems = _ensureOption(kProfileLanguages, _language);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(UIConstants.paddingStandard),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Profile Details',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  border: OutlineInputBorder(),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Name is required' : null,
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              TextFormField(
                controller: _cityController,
                decoration: const InputDecoration(
                  labelText: 'City',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              TextFormField(
                controller: _birthdateController,
                readOnly: true,
                onTap: _pickBirthdate,
                decoration: InputDecoration(
                  labelText: 'Birthdate (YYYY-MM-DD)',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.calendar_today_outlined),
                    onPressed: _pickBirthdate,
                  ),
                ),
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              DropdownButtonFormField<String>(
                initialValue: _gender,
                decoration: const InputDecoration(
                  labelText: 'Gender',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final (value, label) in kProfileGenders)
                    DropdownMenuItem(value: value, child: Text(label)),
                ],
                onChanged: (v) => setState(() => _gender = v ?? _gender),
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _heightController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Height (cm)',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final parsed = int.tryParse(v.trim());
                        if (parsed == null || parsed < 50 || parsed > 272) {
                          return '50–272 cm';
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: UIConstants.paddingMedium),
                  Expanded(
                    child: TextFormField(
                      controller: _maxHrController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Max HR (bpm)',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final parsed = int.tryParse(v.trim());
                        if (parsed == null || parsed < 30 || parsed > 250) {
                          return '30–250 bpm';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              DropdownButtonFormField<String>(
                initialValue: _units,
                decoration: const InputDecoration(
                  labelText: 'Units',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final (value, label) in kProfileUnits)
                    DropdownMenuItem(value: value, child: Text(label)),
                ],
                onChanged: (v) => setState(() => _units = v ?? _units),
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              DropdownButtonFormField<String>(
                initialValue: _weightUnits ?? '',
                decoration: const InputDecoration(
                  labelText: 'Weight units',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(value: '', child: Text('Follow units')),
                  DropdownMenuItem(value: 'metric', child: Text('Kilograms (kg)')),
                  DropdownMenuItem(value: 'imperial', child: Text('Pounds (lb)')),
                ],
                onChanged: (v) => setState(
                  () => _weightUnits = (v == null || v.isEmpty) ? null : v,
                ),
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              DropdownButtonFormField<String>(
                initialValue: _currency,
                decoration: const InputDecoration(
                  labelText: 'Currency',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final (value, label) in kProfileCurrencies)
                    DropdownMenuItem(value: value, child: Text(label)),
                ],
                onChanged: (v) => setState(() => _currency = v ?? _currency),
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              DropdownButtonFormField<String>(
                initialValue: _firstDayOfWeek,
                decoration: const InputDecoration(
                  labelText: 'First day of week',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final (value, label) in kProfileWeekDays)
                    DropdownMenuItem(value: value, child: Text(label)),
                ],
                onChanged: (v) =>
                    setState(() => _firstDayOfWeek = v ?? _firstDayOfWeek),
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              DropdownButtonFormField<String>(
                initialValue: _language,
                decoration: const InputDecoration(
                  labelText: 'Preferred language',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final (value, label) in languageItems)
                    DropdownMenuItem(value: value, child: Text(label)),
                ],
                onChanged: (v) => setState(() => _language = v ?? _language),
              ),
              const SizedBox(height: UIConstants.paddingMedium),
              TextFormField(
                controller: _timezoneController,
                decoration: const InputDecoration(
                  labelText: 'Timezone (IANA, e.g. Europe/Ljubljana)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: UIConstants.paddingStandard),
              FilledButton(
                onPressed: widget.isSaving ? null : _submit,
                child: Text(widget.isSaving ? 'Saving...' : 'Save Profile'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<(String, String)> _ensureOption(
    List<(String, String)> items,
    String current,
  ) {
    if (items.any((item) => item.$1 == current)) return items;
    return [...items, (current, current)];
  }
}
