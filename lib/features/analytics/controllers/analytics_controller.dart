import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/services/analytics_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';

/// Coordinates state, filters, and server requests for the Mobile Analytics
/// dashboard across all six sections.
class AnalyticsController extends SafeNotifier {
  AnalyticsController({required AnalyticsService service, int? initialYear})
    : _service = service,
      _selectedYear = initialYear ?? DateTime.now().year;

  final AnalyticsService _service;

  AnalyticsSection _selectedSection = AnalyticsSection.fitness;
  AnalyticsSportFilter _sportFilter = AnalyticsSportFilter.all;
  int _timeframeDays = 180;
  AnalyticsZoneMetric _zoneMetric = AnalyticsZoneMetric.hr;
  AnalyticsProgressionMetric _progressionMetric =
      AnalyticsProgressionMetric.distance;
  int _selectedYear;

  bool _isLoading = false;
  bool _isRecomputing = false;
  bool _isSavingAthleteSettings = false;
  String? _rematchingSegmentId;
  String? _expandedSegmentId;
  String? _loadingEffortsSegmentId;
  Object? _error;
  String? _statusMessage;

  FitnessTrendData? _fitnessTrend;
  List<AthleteSettingsRecord> _athleteSettings =
      const <AthleteSettingsRecord>[];
  ZoneDistributionData? _zoneDistribution;
  YearProgressionsData? _yearProgressions;
  BestEffortsData? _bestEfforts;
  HeatmapData? _heatmap;
  List<PrivateSegmentItem> _segments = const <PrivateSegmentItem>[];
  final Map<String, List<SegmentEffortItem>> _segmentEfforts =
      <String, List<SegmentEffortItem>>{};
  EddingtonData? _eddington;
  CalendarData? _calendar;
  RewindData? _rewind;

  int _requestGeneration = 0;

  AnalyticsSection get selectedSection => _selectedSection;
  AnalyticsSportFilter get sportFilter => _sportFilter;
  int get timeframeDays => _timeframeDays;
  AnalyticsZoneMetric get zoneMetric => _zoneMetric;
  AnalyticsProgressionMetric get progressionMetric => _progressionMetric;
  int get selectedYear => _selectedYear;

  bool get isLoading => _isLoading;
  bool get isRecomputing => _isRecomputing;
  bool get isSavingAthleteSettings => _isSavingAthleteSettings;
  String? get rematchingSegmentId => _rematchingSegmentId;
  String? get expandedSegmentId => _expandedSegmentId;
  String? get loadingEffortsSegmentId => _loadingEffortsSegmentId;
  Object? get error => _error;
  String? get statusMessage => _statusMessage;

  FitnessTrendData? get fitnessTrend => _fitnessTrend;
  List<AthleteSettingsRecord> get athleteSettings => _athleteSettings;
  ZoneDistributionData? get zoneDistribution => _zoneDistribution;
  YearProgressionsData? get yearProgressions => _yearProgressions;
  BestEffortsData? get bestEfforts => _bestEfforts;
  HeatmapData? get heatmap => _heatmap;
  List<PrivateSegmentItem> get segments => _segments;
  List<SegmentEffortItem>? effortsForSegment(String segmentId) =>
      _segmentEfforts[segmentId];
  EddingtonData? get eddington => _eddington;
  CalendarData? get calendar => _calendar;
  RewindData? get rewind => _rewind;

  /// Loads data for the currently active section.
  Future<void> refresh() => _loadSection(_selectedSection);

  /// Switches the active analytics section and loads its data.
  Future<void> selectSection(AnalyticsSection section) async {
    if (_selectedSection == section && _hasDataFor(section) && _error == null) {
      return;
    }
    _selectedSection = section;
    _error = null;
    notify();
    await _loadSection(section);
  }

  /// Updates the sport filter and reloads the active section.
  Future<void> setSportFilter(AnalyticsSportFilter filter) async {
    if (_sportFilter == filter) return;
    _sportFilter = filter;
    notify();
    await _loadSection(_selectedSection);
  }

  /// Updates the trailing lookback window in days (Fitness & Zones).
  Future<void> setTimeframeDays(int days) async {
    if (_timeframeDays == days) return;
    _timeframeDays = days;
    notify();
    await _loadSection(_selectedSection);
  }

  /// Switches the physiological metric shown in the Zones panel.
  Future<void> setZoneMetric(AnalyticsZoneMetric metric) async {
    if (_zoneMetric == metric) return;
    _zoneMetric = metric;
    notify();
    await _loadSection(AnalyticsSection.zones);
  }

  /// Switches the cumulative metric shown in the Year Progressions chart.
  Future<void> setProgressionMetric(AnalyticsProgressionMetric metric) async {
    if (_progressionMetric == metric) return;
    _progressionMetric = metric;
    notify();
    await _loadSection(AnalyticsSection.progressions);
  }

  /// Switches the calendar year shown in the Rewind / Calendar panel.
  Future<void> setSelectedYear(int year) async {
    if (_selectedYear == year) return;
    _selectedYear = year;
    notify();
    await _loadSection(AnalyticsSection.rewind);
  }

  /// Expands or collapses a private segment and loads its efforts on first
  /// expansion.
  Future<void> toggleSegmentExpanded(String segmentId) async {
    if (_expandedSegmentId == segmentId) {
      _expandedSegmentId = null;
      notify();
      return;
    }

    _expandedSegmentId = segmentId;
    notify();

    if (!_segmentEfforts.containsKey(segmentId)) {
      await _loadSegmentEfforts(segmentId);
    }
  }

  /// Triggers server-side rematching of a private segment and refreshes its
  /// efforts.
  Future<void> rematchSegment(String segmentId) async {
    if (_rematchingSegmentId != null) return;
    _rematchingSegmentId = segmentId;
    _error = null;
    _statusMessage = null;
    notify();

    try {
      final result = await _service.rematchSegment(segmentId);
      if (isDisposed) return;
      _statusMessage = 'Matched ${result.effortsMatched} efforts';
      _expandedSegmentId = segmentId;
      await _loadSegmentEfforts(segmentId);
    } catch (error) {
      if (isDisposed) return;
      _error = error;
    } finally {
      if (!isDisposed) {
        _rematchingSegmentId = null;
        notify();
      }
    }
  }

  /// Triggers a full analytics recompute on the server and reloads the active
  /// section.
  Future<void> recompute() async {
    if (_isRecomputing) return;
    _isRecomputing = true;
    _error = null;
    _statusMessage = null;
    notify();

    try {
      final result = await _service.recompute();
      if (isDisposed) return;
      _segmentEfforts.clear();
      _statusMessage =
          'Processed ${result.activitiesProcessed} activities · '
          '${result.segmentsMatched} segment matches';
      await _loadSection(_selectedSection);
    } catch (error) {
      if (isDisposed) return;
      _error = error;
    } finally {
      if (!isDisposed) {
        _isRecomputing = false;
        notify();
      }
    }
  }

  /// Loads only effective-dated athlete settings (used by standalone Settings
  /// shortcuts such as `AthleteZonesScreen`).
  Future<void> loadAthleteSettings() async {
    final generation = ++_requestGeneration;
    _isLoading = true;
    _error = null;
    notify();

    try {
      final settings = await _service.fetchAthleteSettings();
      if (_isStale(generation)) return;
      _athleteSettings = _sortAthleteSettings(settings);
    } catch (error) {
      if (_isStale(generation)) return;
      _error = error;
    } finally {
      if (!_isStale(generation)) {
        _isLoading = false;
        notify();
      }
    }
  }

  /// Creates a dated athlete threshold profile and refreshes the list.
  Future<bool> createAthleteSettings({
    required String effectiveFrom,
    required int maxHr,
    required int restingHr,
    int? lthr,
    int? ftpWatts,
    int? runningThresholdPaceSecKm,
    double? weightKg,
    List<ZoneBoundModel>? hrZones,
    List<ZoneBoundModel>? powerZones,
    List<ZoneBoundModel>? paceZones,
  }) => _runAthleteSettingsMutation(
    successMessage: 'Athlete settings saved.',
    action: () async {
      final created = await _service.createAthleteSettings(
        effectiveFrom: effectiveFrom,
        maxHr: maxHr,
        restingHr: restingHr,
        lthr: lthr,
        ftpWatts: ftpWatts,
        runningThresholdPaceSecKm: runningThresholdPaceSecKm,
        weightKg: weightKg,
        hrZones: hrZones,
        powerZones: powerZones,
        paceZones: paceZones,
      );
      if (isDisposed) return;
      _athleteSettings = _sortAthleteSettings([..._athleteSettings, created]);
    },
  );

  /// Updates an existing dated athlete threshold profile with `If-Match`.
  Future<bool> updateAthleteSettings(
    String settingsId, {
    required String effectiveFrom,
    required int maxHr,
    required int restingHr,
    int? lthr,
    int? ftpWatts,
    int? runningThresholdPaceSecKm,
    double? weightKg,
    List<ZoneBoundModel>? hrZones,
    List<ZoneBoundModel>? powerZones,
    List<ZoneBoundModel>? paceZones,
    required int version,
  }) => _runAthleteSettingsMutation(
    successMessage: 'Athlete settings updated.',
    action: () async {
      final updated = await _service.updateAthleteSettings(
        settingsId,
        effectiveFrom: effectiveFrom,
        maxHr: maxHr,
        restingHr: restingHr,
        lthr: lthr,
        ftpWatts: ftpWatts,
        runningThresholdPaceSecKm: runningThresholdPaceSecKm,
        weightKg: weightKg,
        hrZones: hrZones,
        powerZones: powerZones,
        paceZones: paceZones,
        version: version,
      );
      if (isDisposed) return;
      _athleteSettings = _sortAthleteSettings([
        for (final item in _athleteSettings)
          if (item.id == settingsId) updated else item,
      ]);
    },
  );

  /// Deletes an effective-dated athlete threshold profile.
  Future<bool> deleteAthleteSettings(String settingsId) =>
      _runAthleteSettingsMutation(
        successMessage: 'Athlete settings deleted.',
        action: () async {
          await _service.deleteAthleteSettings(settingsId);
          if (isDisposed) return;
          _athleteSettings = [
            for (final item in _athleteSettings)
              if (item.id != settingsId) item,
          ];
        },
      );

  Future<bool> _runAthleteSettingsMutation({
    required String successMessage,
    required Future<void> Function() action,
  }) async {
    if (_isSavingAthleteSettings) return false;
    _isSavingAthleteSettings = true;
    _error = null;
    _statusMessage = null;
    notify();

    try {
      await action();
      if (isDisposed) return true;
      _statusMessage = successMessage;
      return true;
    } catch (error) {
      if (isDisposed) return false;
      _error = error;
      return false;
    } finally {
      if (!isDisposed) {
        _isSavingAthleteSettings = false;
        notify();
      }
    }
  }

  Future<List<AthleteSettingsRecord>?> _loadAthleteSettingsQuietly() async {
    try {
      return await _service.fetchAthleteSettings();
    } catch (_) {
      return null;
    }
  }

  static List<AthleteSettingsRecord> _sortAthleteSettings(
    List<AthleteSettingsRecord> records,
  ) {
    final sorted = List<AthleteSettingsRecord>.of(records);
    sorted.sort((a, b) => b.effectiveFrom.compareTo(a.effectiveFrom));
    return sorted;
  }

  Future<void> _loadSection(AnalyticsSection section) async {
    final generation = ++_requestGeneration;
    _isLoading = true;
    _error = null;
    notify();

    try {
      switch (section) {
        case AnalyticsSection.fitness:
          final (trend, settings) = await (
            _service.getFitnessTrend(
              days: _timeframeDays,
              sportCategory: _sportFilter,
            ),
            _loadAthleteSettingsQuietly(),
          ).wait;
          if (_isStale(generation)) return;
          _fitnessTrend = trend;
          if (settings != null) {
            _athleteSettings = _sortAthleteSettings(settings);
          }
        case AnalyticsSection.zones:
          final zones = await _service.getZoneDistribution(
            days: _timeframeDays <= 0 ? 365 : _timeframeDays,
            metric: _zoneMetric,
            sportCategory: _sportFilter,
          );
          if (_isStale(generation)) return;
          _zoneDistribution = zones;
        case AnalyticsSection.progressions:
          final (progressions, bestEfforts) = await (
            _service.getYearProgressions(
              metric: _progressionMetric,
              sportCategory: _sportFilter,
            ),
            _service.getBestEfforts(sportCategory: _sportFilter),
          ).wait;
          if (_isStale(generation)) return;
          _yearProgressions = progressions;
          _bestEfforts = bestEfforts;
        case AnalyticsSection.heatmap:
          final heatmap = await _service.getHeatmap(
            sportCategory: _sportFilter,
          );
          if (_isStale(generation)) return;
          _heatmap = heatmap;
        case AnalyticsSection.segments:
          final segments = await _service.listSegments();
          if (_isStale(generation)) return;
          _segments = segments;
        case AnalyticsSection.rewind:
          final eddingtonSport = _sportFilter == AnalyticsSportFilter.all
              ? AnalyticsSportFilter.ride
              : _sportFilter;
          final (eddington, calendar, rewind) = await (
            _service.getEddington(sportCategory: eddingtonSport),
            _service.getCalendar(
              year: _selectedYear,
              sportCategory: _sportFilter,
            ),
            _service.getRewind(year: _selectedYear),
          ).wait;
          if (_isStale(generation)) return;
          _eddington = eddington;
          _calendar = calendar;
          _rewind = rewind;
      }
    } catch (error) {
      if (_isStale(generation)) return;
      _error = error;
    } finally {
      if (!_isStale(generation)) {
        _isLoading = false;
        notify();
      }
    }
  }

  Future<void> _loadSegmentEfforts(String segmentId) async {
    _loadingEffortsSegmentId = segmentId;
    notify();

    try {
      final efforts = await _service.listSegmentEfforts(segmentId);
      if (isDisposed) return;
      _segmentEfforts[segmentId] = efforts;
    } catch (error) {
      if (isDisposed) return;
      _error = error;
    } finally {
      if (!isDisposed) {
        if (_loadingEffortsSegmentId == segmentId) {
          _loadingEffortsSegmentId = null;
        }
        notify();
      }
    }
  }

  bool _isStale(int generation) =>
      isDisposed || generation != _requestGeneration;

  bool _hasDataFor(AnalyticsSection section) {
    return switch (section) {
      AnalyticsSection.fitness => _fitnessTrend != null,
      AnalyticsSection.zones => _zoneDistribution != null,
      AnalyticsSection.progressions =>
        _yearProgressions != null && _bestEfforts != null,
      AnalyticsSection.heatmap => _heatmap != null,
      AnalyticsSection.segments => _segments.isNotEmpty,
      AnalyticsSection.rewind =>
        _eddington != null && _calendar != null && _rewind != null,
    };
  }
}
