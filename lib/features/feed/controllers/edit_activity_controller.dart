import 'package:endurain/core/models/app_exception.dart';
import 'package:endurain/features/feed/models/feed_models.dart';
import 'package:endurain/features/feed/services/activity_feed_service.dart';
import 'package:endurain/shared/state/safe_notifier.dart';

/// State controller for `EditActivityScreen`.
///
/// Tracks form edits relative to the initial [ServerActivitySummary], loads
/// active gear options, computes a minimal [ActivityEditPatch], and executes
/// optimistic-concurrency `PATCH` / `DELETE` requests with `If-Match`.
class EditActivityController extends SafeNotifier {
  EditActivityController({
    required ActivityFeedService service,
    required this.initial,
  }) : _service = service,
       _name = initial.name,
       _activityType = _normalizeActivityTypeCode(initial.activityType),
       _visibility = _normalizeVisibility(initial.visibility),
       _gearId = initial.gearId,
       _description = initial.description ?? '',
       _privateNotes = initial.privateNotes ?? '',
       _hideMap = initial.hideMap,
       _hideHr = initial.hideHr,
       _hidePower = initial.hidePower,
       _hideSpeed = initial.hideSpeed,
       _hidePace = initial.hidePace,
       _hideElevation = initial.hideElevation,
       _hideCadence = initial.hideCadence,
       _hideLocation = initial.hideLocation,
       _hideStartTime = initial.hideStartTime,
       _hideLaps = initial.hideLaps,
       _hideGear = initial.hideGear;

  final ActivityFeedService _service;
  final ServerActivitySummary initial;

  String _name;
  String _activityType;
  String _visibility;
  String? _gearId;
  String _description;
  String _privateNotes;
  bool _hideMap;
  bool _hideHr;
  bool _hidePower;
  bool _hideSpeed;
  bool _hidePace;
  bool _hideElevation;
  bool _hideCadence;
  bool _hideLocation;
  bool _hideStartTime;
  bool _hideLaps;
  bool _hideGear;

  List<FeedGearOption> _gears = const <FeedGearOption>[];
  bool _isLoadingGears = false;
  bool _isSaving = false;
  bool _isDeleting = false;
  String? _errorMessage;

  String get name => _name;
  String get activityType => _activityType;
  String get visibility => _visibility;
  String? get gearId => _gearId;
  String get description => _description;
  String get privateNotes => _privateNotes;
  bool get hideMap => _hideMap;
  bool get hideHr => _hideHr;
  bool get hidePower => _hidePower;
  bool get hideSpeed => _hideSpeed;
  bool get hidePace => _hidePace;
  bool get hideElevation => _hideElevation;
  bool get hideCadence => _hideCadence;
  bool get hideLocation => _hideLocation;
  bool get hideStartTime => _hideStartTime;
  bool get hideLaps => _hideLaps;
  bool get hideGear => _hideGear;

  List<FeedGearOption> get gears => List<FeedGearOption>.unmodifiable(_gears);
  bool get isLoadingGears => _isLoadingGears;
  bool get isSaving => _isSaving;
  bool get isDeleting => _isDeleting;
  bool get isBusy => _isSaving || _isDeleting;
  String? get errorMessage => _errorMessage;

  Future<void> loadGears() async {
    _isLoadingGears = true;
    notify();
    try {
      final loaded = await _service.listActiveGears();
      if (isDisposed) {
        return;
      }
      _gears = loaded;
    } catch (_) {
      // Non-fatal: users can still edit all other fields without gear list.
    } finally {
      if (!isDisposed) {
        _isLoadingGears = false;
        notify();
      }
    }
  }

  void setName(String value) {
    _name = value;
    _errorMessage = null;
    notify();
  }

  void setActivityType(String value) {
    _activityType = value;
    notify();
  }

  void setVisibility(String value) {
    _visibility = value;
    notify();
  }

  void setGearId(String? value) {
    _gearId = value;
    notify();
  }

  void setDescription(String value) {
    _description = value;
    notify();
  }

  void setPrivateNotes(String value) {
    _privateNotes = value;
    notify();
  }

  void setHideMap(bool v) {
    _hideMap = v;
    notify();
  }

  void setHideHr(bool v) {
    _hideHr = v;
    notify();
  }

  void setHidePower(bool v) {
    _hidePower = v;
    notify();
  }

  void setHideSpeed(bool v) {
    _hideSpeed = v;
    notify();
  }

  void setHidePace(bool v) {
    _hidePace = v;
    notify();
  }

  void setHideElevation(bool v) {
    _hideElevation = v;
    notify();
  }

  void setHideCadence(bool v) {
    _hideCadence = v;
    notify();
  }

  void setHideLocation(bool v) {
    _hideLocation = v;
    notify();
  }

  void setHideStartTime(bool v) {
    _hideStartTime = v;
    notify();
  }

  void setHideLaps(bool v) {
    _hideLaps = v;
    notify();
  }

  void setHideGear(bool v) {
    _hideGear = v;
    notify();
  }

  /// Builds a minimal [ActivityEditPatch] containing only fields changed from
  /// [initial].
  ActivityEditPatch buildPatch() {
    final trimmedName = _name.trim();
    final trimmedDesc = _description.trim();
    final initialDesc = (initial.description ?? '').trim();
    final trimmedNotes = _privateNotes.trim();
    final initialNotes = (initial.privateNotes ?? '').trim();
    final initialType = _normalizeActivityTypeCode(initial.activityType);
    final initialVis = _normalizeVisibility(initial.visibility);

    return ActivityEditPatch(
      name: trimmedName != initial.name ? trimmedName : null,
      description: trimmedDesc != initialDesc && trimmedDesc.isNotEmpty
          ? trimmedDesc
          : null,
      clearDescription: trimmedDesc.isEmpty && initialDesc.isNotEmpty,
      privateNotes: trimmedNotes != initialNotes && trimmedNotes.isNotEmpty
          ? trimmedNotes
          : null,
      clearPrivateNotes: trimmedNotes.isEmpty && initialNotes.isNotEmpty,
      activityType: _activityType != initialType ? _activityType : null,
      visibility: _visibility != initialVis ? _visibility : null,
      gearId: _gearId != initial.gearId && _gearId != null ? _gearId : null,
      clearGearId: _gearId == null && initial.gearId != null,
      hideMap: _hideMap != initial.hideMap ? _hideMap : null,
      hideHr: _hideHr != initial.hideHr ? _hideHr : null,
      hidePower: _hidePower != initial.hidePower ? _hidePower : null,
      hideSpeed: _hideSpeed != initial.hideSpeed ? _hideSpeed : null,
      hidePace: _hidePace != initial.hidePace ? _hidePace : null,
      hideElevation: _hideElevation != initial.hideElevation
          ? _hideElevation
          : null,
      hideCadence: _hideCadence != initial.hideCadence ? _hideCadence : null,
      hideLocation: _hideLocation != initial.hideLocation
          ? _hideLocation
          : null,
      hideStartTime: _hideStartTime != initial.hideStartTime
          ? _hideStartTime
          : null,
      hideLaps: _hideLaps != initial.hideLaps ? _hideLaps : null,
      hideGear: _hideGear != initial.hideGear ? _hideGear : null,
    );
  }

  /// Validates and saves edits via `PATCH /api/v1/activities/{id}`.
  Future<ServerActivitySummary?> save() async {
    if (isBusy) {
      return null;
    }
    if (_name.trim().isEmpty) {
      _errorMessage = 'Activity name is required.';
      notify();
      return null;
    }

    final patch = buildPatch();
    if (patch.isEmpty) {
      return initial;
    }

    _isSaving = true;
    _errorMessage = null;
    notify();

    try {
      final updated = await _service.updateActivity(
        initial.id,
        patch,
        version: initial.version ?? 1,
      );
      if (isDisposed) {
        return null;
      }
      return updated;
    } on AppException catch (error) {
      if (!isDisposed) {
        _errorMessage = error.statusCode == 412
            ? 'This activity was modified elsewhere. Go back and refresh '
                  'before saving again.'
            : (error.details ?? 'Could not save activity changes.');
      }
      return null;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not save activity changes.';
      }
      return null;
    } finally {
      if (!isDisposed) {
        _isSaving = false;
        notify();
      }
    }
  }

  /// Deletes the activity via `DELETE /api/v1/activities/{id}`.
  Future<bool> delete() async {
    if (isBusy) {
      return false;
    }
    _isDeleting = true;
    _errorMessage = null;
    notify();

    try {
      await _service.deleteActivity(initial.id, version: initial.version ?? 1);
      return !isDisposed;
    } on AppException catch (error) {
      if (!isDisposed) {
        _errorMessage = error.statusCode == 412
            ? 'This activity was modified elsewhere. Go back and refresh '
                  'before deleting.'
            : (error.details ?? 'Could not delete activity.');
      }
      return false;
    } catch (_) {
      if (!isDisposed) {
        _errorMessage = 'Could not delete activity.';
      }
      return false;
    } finally {
      if (!isDisposed) {
        _isDeleting = false;
        notify();
      }
    }
  }

  static String _normalizeVisibility(String? raw) {
    return switch (raw?.trim().toLowerCase()) {
      'public' => 'public',
      'followers' => 'followers',
      'private' => 'private',
      _ => 'public',
    };
  }

  static String _normalizeActivityTypeCode(String raw) {
    final trimmed = raw.trim().toLowerCase();
    return switch (trimmed) {
      '1' => 'run',
      '2' => 'trail_run',
      '3' => 'virtual_run',
      '4' => 'ride',
      '5' => 'gravel_ride',
      '6' => 'mtb_ride',
      '7' => 'virtual_ride',
      '8' => 'lap_swimming',
      '9' => 'open_water_swimming',
      '10' => 'workout',
      '11' => 'walk',
      '12' => 'hike',
      '13' => 'rowing',
      '14' => 'yoga',
      '15' => 'alpine_ski',
      '16' => 'nordic_ski',
      '17' => 'snowboard',
      '19' => 'strength_training',
      '20' => 'crossfit',
      '21' => 'tennis',
      '27' => 'commuting_ride',
      '28' => 'indoor_ride',
      '29' => 'mixed_surface_ride',
      '31' => 'indoor_walk',
      '32' => 'stand_up_paddling',
      '33' => 'surf',
      '34' => 'track_run',
      '35' => 'ebike_ride',
      '36' => 'ebike_mountain_ride',
      '37' => 'ice_skate',
      '38' => 'soccer',
      '39' => 'padel',
      '40' => 'treadmill_run',
      '41' => 'cardio_training',
      '42' => 'kayaking',
      '43' => 'sailing',
      '45' => 'inline_skating',
      '46' => 'hiit',
      _ => trimmed.isEmpty ? 'workout' : trimmed,
    };
  }
}
