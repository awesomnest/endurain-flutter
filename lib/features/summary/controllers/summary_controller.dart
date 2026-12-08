import 'package:endurain/features/summary/models/summary_models.dart';
import 'package:endurain/features/summary/services/summary_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';
import 'package:intl/intl.dart';

/// Controller for Weekly/Monthly/Yearly/Lifetime activity summaries and the
/// interactive Month calendar.
class SummaryController extends SafeNotifier {
  SummaryController({
    required SummaryService service,
    DateTime Function()? nowProvider,
  }) : _service = service,
       _now = nowProvider ?? DateTime.now {
    final today = _todayDate();
    _anchorDate = today;
    _selectedCalendarDay = today;
  }

  final SummaryService _service;
  final DateTime Function() _now;

  SummaryPeriod _period = SummaryPeriod.week;
  late DateTime _anchorDate;
  String? _activityTypeFilter;
  SummaryMetric _selectedMetric = SummaryMetric.distance;
  bool _showCalendar = false;
  DateTime? _selectedCalendarDay;

  ActivitySummaryData? _summary;
  List<CalendarDayActivity> _monthActivities = const <CalendarDayActivity>[];
  bool _isLoading = false;
  Object? _error;

  SummaryPeriod get period => _period;
  DateTime get anchorDate => _anchorDate;
  String? get activityTypeFilter => _activityTypeFilter;
  SummaryMetric get selectedMetric => _selectedMetric;
  bool get showCalendar => _showCalendar;
  DateTime? get selectedCalendarDay => _selectedCalendarDay;
  ActivitySummaryData? get summary => _summary;
  List<CalendarDayActivity> get monthActivities => _monthActivities;
  bool get isLoading => _isLoading;
  Object? get error => _error;

  DateTime _todayDate() {
    final n = _now();
    return DateTime(n.year, n.month, n.day);
  }

  /// Whether navigating forward to the next period is permitted.
  bool get canGoNext {
    final today = _todayDate();
    switch (_period) {
      case SummaryPeriod.week:
        final currentWeekStart = _startOfWeek(today);
        final anchorWeekStart = _startOfWeek(_anchorDate);
        return anchorWeekStart.isBefore(currentWeekStart);
      case SummaryPeriod.month:
        return _anchorDate.year < today.year ||
            (_anchorDate.year == today.year && _anchorDate.month < today.month);
      case SummaryPeriod.year:
        return _anchorDate.year < today.year;
      case SummaryPeriod.lifetime:
        return false;
    }
  }

  /// Human-readable title for the active period and anchor date.
  String get periodLabel {
    switch (_period) {
      case SummaryPeriod.week:
        final start = _startOfWeek(_anchorDate);
        final end = start.add(const Duration(days: 6));
        final fmt = DateFormat('MMM d');
        return '${fmt.format(start)} – ${fmt.format(end)}, ${end.year}';
      case SummaryPeriod.month:
        return DateFormat('MMMM yyyy').format(_anchorDate);
      case SummaryPeriod.year:
        return '${_anchorDate.year}';
      case SummaryPeriod.lifetime:
        return 'All Time';
    }
  }

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notify();

    try {
      final dateParam =
          _period == SummaryPeriod.week || _period == SummaryPeriod.month
          ? _anchorDate
          : null;
      final yearParam = _period == SummaryPeriod.year ? _anchorDate.year : null;

      if (_period == SummaryPeriod.month) {
        final monthStart = DateTime(_anchorDate.year, _anchorDate.month, 1);
        final monthEnd = DateTime(_anchorDate.year, _anchorDate.month + 1, 0);
        final results = await Future.wait<Object>([
          _service.getSummary(
            period: _period,
            date: dateParam,
            activityType: _activityTypeFilter,
          ),
          _service.listActivitiesInRange(
            monthStart,
            monthEnd,
            activityType: _activityTypeFilter,
          ),
        ]);
        _summary = results[0] as ActivitySummaryData;
        _monthActivities = results[1] as List<CalendarDayActivity>;
      } else {
        _summary = await _service.getSummary(
          period: _period,
          date: dateParam,
          year: yearParam,
          activityType: _activityTypeFilter,
        );
        _monthActivities = const <CalendarDayActivity>[];
      }
    } catch (error) {
      _error = error;
    } finally {
      _isLoading = false;
      notify();
    }
  }

  Future<void> setPeriod(SummaryPeriod next) async {
    if (_period == next) return;
    _period = next;
    if (next != SummaryPeriod.month) {
      _showCalendar = false;
    }
    notify();
    await load();
  }

  Future<void> goPrevious() async {
    switch (_period) {
      case SummaryPeriod.week:
        _anchorDate = _anchorDate.subtract(const Duration(days: 7));
      case SummaryPeriod.month:
        _anchorDate = DateTime(_anchorDate.year, _anchorDate.month - 1, 1);
        _selectedCalendarDay = _anchorDate;
      case SummaryPeriod.year:
        _anchorDate = DateTime(_anchorDate.year - 1, 1, 1);
      case SummaryPeriod.lifetime:
        return;
    }
    notify();
    await load();
  }

  Future<void> goNext() async {
    if (!canGoNext) return;
    final today = _todayDate();
    switch (_period) {
      case SummaryPeriod.week:
        final next = _anchorDate.add(const Duration(days: 7));
        _anchorDate = next.isAfter(today) ? today : next;
      case SummaryPeriod.month:
        final next = DateTime(_anchorDate.year, _anchorDate.month + 1, 1);
        _anchorDate = next.isAfter(today)
            ? DateTime(today.year, today.month, 1)
            : next;
        _selectedCalendarDay = _anchorDate;
      case SummaryPeriod.year:
        final nextYear = (_anchorDate.year + 1).clamp(1970, today.year);
        _anchorDate = DateTime(nextYear, 1, 1);
      case SummaryPeriod.lifetime:
        return;
    }
    notify();
    await load();
  }

  Future<void> setAnchorDate(DateTime date) async {
    final today = _todayDate();
    final clamped = date.isAfter(today)
        ? today
        : DateTime(date.year, date.month, date.day);
    _anchorDate = clamped;
    _selectedCalendarDay = clamped;
    notify();
    await load();
  }

  Future<void> setActivityTypeFilter(String? activityType) async {
    if (_activityTypeFilter == activityType) return;
    _activityTypeFilter = activityType;
    notify();
    await load();
  }

  void setSelectedMetric(SummaryMetric metric) {
    if (_selectedMetric == metric) return;
    _selectedMetric = metric;
    notify();
  }

  void setShowCalendar(bool show) {
    if (_showCalendar == show) return;
    _showCalendar = show;
    notify();
  }

  void selectCalendarDay(DateTime day) {
    _selectedCalendarDay = DateTime(day.year, day.month, day.day);
    notify();
  }

  static DateTime _startOfWeek(DateTime date) {
    final offset = date.weekday - DateTime.monday;
    return DateTime(date.year, date.month, date.day - offset);
  }
}
