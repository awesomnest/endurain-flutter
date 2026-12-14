import 'package:endurain/features/wellness/models/wellness_models.dart';
import 'package:endurain/features/wellness/services/wellness_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';

/// State and actions for `WellnessScreen`: today's cards (Steps, Sleep, RHR,
/// Weight, Water), interactive trend chart, sleep detail loader, manual
/// Weight/Water logging, Targets editor, and Watch Sync trigger.
class WellnessController extends SafeNotifier {
  WellnessController({
    required WellnessService service,
    Future<void> Function()? onSyncWatch,
  }) : _service = service,
       _onSyncWatch = onSyncWatch;

  final WellnessService _service;
  final Future<void> Function()? _onSyncWatch;

  bool _isLoading = false;
  bool _isSaving = false;
  bool _isChartLoading = false;
  bool _isSyncingWatch = false;
  String? _errorMessage;
  String? _statusMessage;

  WellnessMetric _selectedMetric = WellnessMetric.steps;
  WellnessInterval _selectedInterval = WellnessInterval.last30Days;

  List<WellnessStepsRecord> _steps = const <WellnessStepsRecord>[];
  List<WellnessSleepRecord> _sleep = const <WellnessSleepRecord>[];
  List<WellnessWeightRecord> _weight = const <WellnessWeightRecord>[];
  List<WellnessWaterRecord> _water = const <WellnessWaterRecord>[];
  List<WellnessChartPoint> _chartPoints = const <WellnessChartPoint>[];
  WellnessTargets? _targets;

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  bool get isChartLoading => _isChartLoading;
  bool get isSyncingWatch => _isSyncingWatch;
  bool get canSyncWatch => _onSyncWatch != null;
  String? get errorMessage => _errorMessage;
  String? get statusMessage => _statusMessage;

  WellnessMetric get selectedMetric => _selectedMetric;
  WellnessInterval get selectedInterval => _selectedInterval;

  List<WellnessStepsRecord> get steps => _steps;
  List<WellnessSleepRecord> get sleep => _sleep;
  List<WellnessChartPoint> get chartPoints => _chartPoints;
  WellnessTargets? get targets => _targets;

  WellnessStepsRecord? get latestSteps => _steps.isEmpty ? null : _steps.first;
  WellnessSleepRecord? get latestSleep => _sleep.isEmpty ? null : _sleep.first;
  WellnessWeightRecord? get latestWeight =>
      _weight.isEmpty ? null : _weight.first;
  WellnessWaterRecord? get latestWater => _water.isEmpty ? null : _water.first;

  String get todayDateString {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }

  Future<void> load() async {
    _isLoading = true;
    _errorMessage = null;
    notify();

    try {
      final results = await Future.wait<Object?>([
        _service.listSteps(),
        _service.listSleep(),
        _service.listWeight(),
        _service.listWater(),
        _service.getTargets(),
        _service.fetchChart(_selectedMetric, _selectedInterval),
      ]);
      if (isDisposed) return;
      _steps = results[0]! as List<WellnessStepsRecord>;
      _sleep = results[1]! as List<WellnessSleepRecord>;
      _weight = results[2]! as List<WellnessWeightRecord>;
      _water = results[3]! as List<WellnessWaterRecord>;
      _targets = results[4] as WellnessTargets?;
      _chartPoints = results[5]! as List<WellnessChartPoint>;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not load health & wellness data.';
      }
    } finally {
      if (!isDisposed) {
        _isLoading = false;
        notify();
      }
    }
  }

  Future<void> selectMetric(WellnessMetric metric) async {
    if (_selectedMetric == metric) return;
    _selectedMetric = metric;
    await _reloadChart();
  }

  Future<void> selectInterval(WellnessInterval interval) async {
    if (_selectedInterval == interval) return;
    _selectedInterval = interval;
    await _reloadChart();
  }

  Future<void> _reloadChart() async {
    _isChartLoading = true;
    notify();
    try {
      final points = await _service.fetchChart(
        _selectedMetric,
        _selectedInterval,
      );
      if (isDisposed) return;
      _chartPoints = points;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not load trend chart.';
      }
    } finally {
      if (!isDisposed) {
        _isChartLoading = false;
        notify();
      }
    }
  }

  Future<WellnessSleepRecord?> loadSleepDetail(String sleepId) async {
    try {
      return await _service.getSleepDetail(sleepId);
    } catch (_) {
      return null;
    }
  }

  Future<bool> logWeight({
    required double weightKg,
    double? bodyFatPercent,
    String? date,
  }) async {
    _isSaving = true;
    _errorMessage = null;
    _statusMessage = null;
    notify();
    try {
      final targetDate = date ?? todayDateString;
      WellnessWeightRecord? existing;
      for (final r in _weight) {
        if (r.date == targetDate) {
          existing = r;
          break;
        }
      }
      await _service.upsertWeight(
        date: targetDate,
        weightKg: weightKg,
        bodyFatPercent: bodyFatPercent,
        existing: existing,
      );
      if (isDisposed) return true;
      _statusMessage = 'Weight logged.';
      await load();
      return true;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not save weight entry.';
      }
      return false;
    } finally {
      if (!isDisposed) {
        _isSaving = false;
        notify();
      }
    }
  }

  Future<bool> logWater({
    required double amountMl,
    bool addToToday = false,
    String? date,
  }) async {
    _isSaving = true;
    _errorMessage = null;
    _statusMessage = null;
    notify();
    try {
      final targetDate = date ?? todayDateString;
      WellnessWaterRecord? existing;
      for (final r in _water) {
        if (r.date == targetDate) {
          existing = r;
          break;
        }
      }
      final nextAmount = addToToday && existing != null
          ? existing.amountMl + amountMl
          : amountMl;
      await _service.upsertWater(
        date: targetDate,
        amountMl: nextAmount,
        existing: existing,
      );
      if (isDisposed) return true;
      _statusMessage = 'Water intake updated.';
      await load();
      return true;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not save water intake.';
      }
      return false;
    } finally {
      if (!isDisposed) {
        _isSaving = false;
        notify();
      }
    }
  }

  Future<bool> saveTargets({
    int? steps,
    int? sleepSeconds,
    double? weightKg,
    double? waterMl,
  }) async {
    final current = _targets;
    if (current == null) {
      _errorMessage = 'Targets are not initialized on the server yet.';
      notify();
      return false;
    }
    _isSaving = true;
    _errorMessage = null;
    _statusMessage = null;
    notify();
    try {
      _targets = await _service.updateTargets(
        version: current.version,
        steps: steps,
        sleepSeconds: sleepSeconds,
        weightKg: weightKg,
        waterMl: waterMl,
      );
      if (isDisposed) return true;
      _statusMessage = 'Daily health targets saved.';
      return true;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not update health targets.';
      }
      return false;
    } finally {
      if (!isDisposed) {
        _isSaving = false;
        notify();
      }
    }
  }

  Future<void> syncWatchNow() async {
    final sync = _onSyncWatch;
    if (sync == null || _isSyncingWatch) return;
    _isSyncingWatch = true;
    _errorMessage = null;
    _statusMessage = null;
    notify();
    try {
      await sync();
      if (isDisposed) return;
      _statusMessage = 'Watch sync complete.';
      await load();
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not sync watch health data.';
      }
    } finally {
      if (!isDisposed) {
        _isSyncingWatch = false;
        notify();
      }
    }
  }
}
