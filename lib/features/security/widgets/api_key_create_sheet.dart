import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/security/models/security_models.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

/// Input collected from [showApiKeyCreateSheet] prior to step-up verification.
@immutable
class ApiKeyCreateInput {
  const ApiKeyCreateInput({
    required this.name,
    required this.scopes,
    this.expiresAt,
  });

  final String name;
  final List<String> scopes;
  final DateTime? expiresAt;
}

/// Opens a sheet to configure a new API key's name, expiry, and scopes.
Future<ApiKeyCreateInput?> showApiKeyCreateSheet(BuildContext context) {
  return showModalBottomSheet<ApiKeyCreateInput>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
      ),
      child: const _ApiKeyCreateSheet(),
    ),
  );
}

/// Shows the newly created API key secret once with a copy button.
Future<void> showCreatedApiKeyDialog(
  BuildContext context, {
  required CreatedApiKey created,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => AlertDialog(
      title: Text('API Key Created: ${created.item.name}'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Copy your API key now. For your security it cannot be viewed again.',
          ),
          const SizedBox(height: UIConstants.paddingMedium),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(UIConstants.paddingMedium),
            decoration: BoxDecoration(
              color: Theme.of(dialogContext).colorScheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(10),
            ),
            child: SelectableText(
              created.rawKey,
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: created.rawKey));
            if (!context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('API key copied')),
            );
          },
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('Copy Key'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Done'),
        ),
      ],
    ),
  );
}

class _ApiKeyCreateSheet extends StatefulWidget {
  const _ApiKeyCreateSheet();

  @override
  State<_ApiKeyCreateSheet> createState() => _ApiKeyCreateSheetState();
}

class _ApiKeyCreateSheetState extends State<_ApiKeyCreateSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final Set<String> _selectedScopes = <String>{'activities:read'};
  DateTime? _expiresAt;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickExpiryDate() async {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiresAt ?? now.add(const Duration(days: 90)),
      firstDate: tomorrow,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) {
      setState(
        () => _expiresAt = DateTime.utc(
          picked.year,
          picked.month,
          picked.day,
          23,
          59,
          59,
        ),
      );
    }
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedScopes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select at least one scope')),
      );
      return;
    }
    Navigator.of(context).pop(
      ApiKeyCreateInput(
        name: _nameController.text.trim(),
        scopes: _selectedScopes.toList()..sort(),
        expiresAt: _expiresAt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final expiryText = _expiresAt == null
        ? 'Server maximum (default)'
        : DateFormat('yyyy-MM-dd').format(_expiresAt!.toLocal());

    return SingleChildScrollView(
      padding: const EdgeInsets.all(UIConstants.paddingStandard),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('New API Key', style: theme.textTheme.titleLarge),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingMedium),
            TextFormField(
              controller: _nameController,
              maxLength: 100,
              decoration: const InputDecoration(
                labelText: 'Key label',
                hintText: 'e.g. Home Assistant sync',
                border: OutlineInputBorder(),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Enter a label for this key';
                }
                return null;
              },
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: const Text('Expiration'),
              subtitle: Text(expiryText),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_expiresAt != null)
                    IconButton(
                      tooltip: 'Reset to default',
                      onPressed: () => setState(() => _expiresAt = null),
                      icon: const Icon(Icons.clear_rounded),
                    ),
                  TextButton(
                    onPressed: _pickExpiryDate,
                    child: const Text('Pick date'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            Text(
              'Scopes (${_selectedScopes.length} selected)',
              style: theme.textTheme.labelLarge,
            ),
            const SizedBox(height: UIConstants.paddingCompact),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final scope in kAllowedApiKeyScopes)
                  FilterChip(
                    label: Text(scope),
                    selected: _selectedScopes.contains(scope),
                    onSelected: (selected) {
                      setState(() {
                        if (selected) {
                          _selectedScopes.add(scope);
                        } else {
                          _selectedScopes.remove(scope);
                        }
                      });
                    },
                  ),
              ],
            ),
            const SizedBox(height: UIConstants.paddingLarge),
            FilledButton(
              onPressed: _submit,
              child: const Text('Create API Key'),
            ),
          ],
        ),
      ),
    );
  }
}
