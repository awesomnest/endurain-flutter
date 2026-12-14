import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/features/wellness/models/wellness_models.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Prompts the user to log today's body weight (and optional body fat %).
Future<({double weightKg, double? bodyFatPercent})?> showLogWeightSheet(
  BuildContext context, {
  required bool isImperial,
  WellnessWeightRecord? current,
}) async {
  final weightCtrl = TextEditingController(
    text: current != null
        ? (isImperial
              ? (current.weightKg * 2.20462).toStringAsFixed(1)
              : current.weightKg.toStringAsFixed(1))
        : '',
  );
  final fatCtrl = TextEditingController(
    text: current?.bodyFatPercent?.toStringAsFixed(1) ?? '',
  );
  final result = await showModalBottomSheet<({double weightKg, double? bodyFatPercent})>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          UIConstants.paddingStandard,
          0,
          UIConstants.paddingStandard,
          MediaQuery.viewInsetsOf(ctx).bottom + UIConstants.paddingLarge,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Log Weight',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
            const SizedBox(height: UIConstants.paddingStandard),
            AdaptiveTextFormField(
              label: isImperial ? 'Weight (lb)' : 'Weight (kg)',
              controller: weightCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: UIConstants.paddingSmall),
            AdaptiveTextFormField(
              label: 'Body fat % (optional)',
              controller: fatCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: UIConstants.paddingStandard),
            AdaptiveButton(
              label: 'Save',
              expand: true,
              onPressed: () {
                final rawW = double.tryParse(weightCtrl.text.trim());
                if (rawW == null || rawW <= 0) return;
                final kg = isImperial ? rawW / 2.20462 : rawW;
                final fat = double.tryParse(fatCtrl.text.trim());
                Navigator.of(ctx).pop((weightKg: kg, bodyFatPercent: fat));
              },
            ),
          ],
        ),
      );
    },
  );
  weightCtrl.dispose();
  fatCtrl.dispose();
  return result;
}

/// Prompts the user to set today's total water intake in milliliters.
Future<double?> showLogWaterSheet(
  BuildContext context, {
  WellnessWaterRecord? current,
}) async {
  final ctrl = TextEditingController(
    text: current != null ? current.amountMl.round().toString() : '2000',
  );
  final result = await showModalBottomSheet<double>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          UIConstants.paddingStandard,
          0,
          UIConstants.paddingStandard,
          MediaQuery.viewInsetsOf(ctx).bottom + UIConstants.paddingLarge,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Log Water Intake', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: UIConstants.paddingStandard),
            AdaptiveTextFormField(
              label: 'Total today (ml)',
              controller: ctrl,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: UIConstants.paddingStandard),
            AdaptiveButton(
              label: 'Save',
              expand: true,
              onPressed: () {
                final ml = double.tryParse(ctrl.text.trim());
                if (ml == null || ml < 0) return;
                Navigator.of(ctx).pop(ml);
              },
            ),
          ],
        ),
      );
    },
  );
  ctrl.dispose();
  return result;
}

/// Prompts the user to edit their daily health targets (Steps, Sleep, Weight, Water).
Future<({int? steps, int? sleepSeconds, double? weightKg, double? waterMl})?>
showHealthTargetsSheet(
  BuildContext context, {
  required bool isImperial,
  WellnessTargets? current,
}) async {
  final stepsCtrl = TextEditingController(
    text: current?.steps?.toString() ?? '',
  );
  final sleepHoursCtrl = TextEditingController(
    text: current?.sleepSeconds != null
        ? (current!.sleepSeconds! / 3600).toStringAsFixed(1)
        : '',
  );
  final weightCtrl = TextEditingController(
    text: current?.weightKg != null
        ? (isImperial
              ? (current!.weightKg! * 2.20462).toStringAsFixed(1)
              : current!.weightKg!.toStringAsFixed(1))
        : '',
  );
  final waterCtrl = TextEditingController(
    text: current?.waterMl?.round().toString() ?? '',
  );

  final result =
      await showModalBottomSheet<
        ({int? steps, int? sleepSeconds, double? weightKg, double? waterMl})
      >(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (ctx) {
          return Padding(
            padding: EdgeInsets.fromLTRB(
              UIConstants.paddingStandard,
              0,
              UIConstants.paddingStandard,
              MediaQuery.viewInsetsOf(ctx).bottom + UIConstants.paddingLarge,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Daily Health Targets',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                  const SizedBox(height: UIConstants.paddingStandard),
                  AdaptiveTextFormField(
                    label: 'Daily steps target',
                    controller: stepsCtrl,
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: UIConstants.paddingSmall),
                  AdaptiveTextFormField(
                    label: 'Sleep target (hours)',
                    controller: sleepHoursCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                  const SizedBox(height: UIConstants.paddingSmall),
                  AdaptiveTextFormField(
                    label: isImperial ? 'Target weight (lb)' : 'Target weight (kg)',
                    controller: weightCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                  ),
                  const SizedBox(height: UIConstants.paddingSmall),
                  AdaptiveTextFormField(
                    label: 'Daily water target (ml)',
                    controller: waterCtrl,
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: UIConstants.paddingStandard),
                  AdaptiveButton(
                    label: 'Save Targets',
                    expand: true,
                    onPressed: () {
                      final steps = int.tryParse(stepsCtrl.text.trim());
                      final sleepH = double.tryParse(sleepHoursCtrl.text.trim());
                      final rawW = double.tryParse(weightCtrl.text.trim());
                      final weightKg = rawW == null
                          ? null
                          : (isImperial ? rawW / 2.20462 : rawW);
                      final waterMl = double.tryParse(waterCtrl.text.trim());
                      Navigator.of(ctx).pop((
                        steps: steps,
                        sleepSeconds: sleepH != null ? (sleepH * 3600).round() : null,
                        weightKg: weightKg,
                        waterMl: waterMl,
                      ));
                    },
                  ),
                ],
              ),
            ),
          );
        },
      );
  stepsCtrl.dispose();
  sleepHoursCtrl.dispose();
  weightCtrl.dispose();
  waterCtrl.dispose();
  return result;
}
