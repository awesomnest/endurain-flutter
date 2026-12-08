import 'dart:async';
import 'dart:math' as math;

import 'package:endurain/core/constants/map_constants.dart';
import 'package:endurain/core/constants/ui_constants.dart';
import 'package:endurain/core/services/map_settings_repository.dart';
import 'package:endurain/core/services/platform/url_launcher_service.dart';
import 'package:endurain/core/theme/app_theme_tokens.dart';
import 'package:endurain/core/theme/brand_colors.dart';
import 'package:endurain/features/analytics/models/analytics_models.dart';
import 'package:endurain/features/analytics/services/analytics_service.dart';
import 'package:endurain/features/analytics/services/segment_range_math.dart';
import 'package:endurain/features/analytics/widgets/analytics_formatters.dart';
import 'package:endurain/features/analytics/widgets/segment_creator_controls.dart';
import 'package:endurain/features/feed/models/server_activity_detail.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:endurain/shared/map/map_style.dart';
import 'package:endurain/shared/map/map_tile_layer.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

/// Full-screen interactive GPS segment creator letting an activity owner carve
/// a `[start..end]` slice from an activity's GPS stream, inspect live metrics,
/// and persist it via `POST /api/v1/analytics/segments`.
class SegmentCreatorScreen extends StatefulWidget {
  const SegmentCreatorScreen({
    super.key,
    required this.activityId,
    required this.activityName,
    required this.points,
    required this.analyticsService,
    this.mapSettingsRepository,
    this.urlLauncher = const UrlLauncherService(),
    this.tileServerUrlOverride,
    this.tileAttributionOverride,
    this.mapStyleOverride,
  });

  final String activityId;
  final String activityName;
  final List<IndexedMapPoint> points;
  final AnalyticsService analyticsService;
  final MapSettingsRepository? mapSettingsRepository;
  final UrlLauncherService urlLauncher;
  final String? tileServerUrlOverride;
  final String? tileAttributionOverride;
  final MapStylePreference? mapStyleOverride;

  @override
  State<SegmentCreatorScreen> createState() => _SegmentCreatorScreenState();
}

class _SegmentCreatorScreenState extends State<SegmentCreatorScreen> {
  final MapController _mapController = MapController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  late int _startPos;
  late int _endPos;
  late String _tileServerUrl;
  String? _tileAttribution;
  late MapStylePreference _mapStyle;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final n = widget.points.length;
    if (n <= 10) {
      _startPos = 0;
      _endPos = math.max(0, n - 1);
    } else {
      _startPos = (n * 0.15).floor();
      _endPos = (n * 0.85).ceil().clamp(_startPos + 1, n - 1);
    }
    _tileServerUrl =
        widget.tileServerUrlOverride ?? MapConstants.defaultTileServerUrl;
    _tileAttribution = widget.tileAttributionOverride;
    _mapStyle =
        widget.mapStyleOverride ??
        widget.mapSettingsRepository?.cachedMapStyle ??
        MapStylePreference.auto;
    if (widget.mapSettingsRepository != null) {
      unawaited(_loadMapSettings());
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadMapSettings() async {
    final repo = widget.mapSettingsRepository;
    if (repo == null) return;
    try {
      final url = widget.tileServerUrlOverride ?? await repo.getTileServerUrl();
      final attr =
          widget.tileAttributionOverride ?? await repo.getTileAttribution();
      final style = widget.mapStyleOverride ?? await repo.getMapStyle();
      if (!mounted) return;
      setState(() {
        _tileServerUrl = url;
        _tileAttribution = attr;
        _mapStyle = style;
      });
    } catch (_) {
      // Keep default tile settings on storage read error.
    }
  }

  void _nudgeStart(int delta) {
    final next = (_startPos + delta).clamp(0, _endPos - 1);
    if (next != _startPos) setState(() => _startPos = next);
  }

  void _nudgeEnd(int delta) {
    final next = (_endPos + delta).clamp(
      _startPos + 1,
      widget.points.length - 1,
    );
    if (next != _endPos) setState(() => _endPos = next);
  }

  void _recenterOnSegment() {
    final slice = _sliceLatLngs();
    final fit = buildSegmentBoundsFit(slice, padding: 36);
    if (fit != null) {
      _mapController.fitCamera(fit);
    } else if (slice.isNotEmpty) {
      _mapController.move(slice.first, MapConstants.defaultZoom);
    }
  }

  List<LatLng> _allLatLngs() => <LatLng>[
    for (final pt in widget.points) pt.point,
  ];

  List<LatLng> _sliceLatLngs() => <LatLng>[
    for (var i = _startPos; i <= _endPos && i < widget.points.length; i++)
      widget.points[i].point,
  ];

  Future<void> _submit(SegmentRangeStats stats) async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final created = await widget.analyticsService.createSegment(
        activityId: widget.activityId,
        name: _nameController.text.trim(),
        description: _descriptionController.text.trim(),
        startIndex: stats.startStreamIndex,
        endIndex: stats.endStreamIndex,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Segment "${created.name}" created')),
      );
      Navigator.of(context).pop<PrivateSegmentItem>(created);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = error.toString();
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = BrandColors.of(context);
    final theme = Theme.of(context);
    final allPoints = _allLatLngs();
    final slicePoints = _sliceLatLngs();
    final stats = computeSegmentRangeStats(
      widget.points,
      startPos: _startPos,
      endPos: _endPos,
    );
    final maxIdx = math.max(1, widget.points.length - 1);

    return Scaffold(
      appBar: AppBar(title: const Text('Create Segment')),
      body: Column(
        children: [
          SizedBox(
            height: 260,
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: buildSegmentMapOptions(allPoints),
                  children: [
                    ...buildMapTileLayers(
                      tileServerUrl: _tileServerUrl,
                      attribution: _tileAttribution,
                      urlLauncher: widget.urlLauncher,
                      brightness: theme.brightness,
                      mapStyle: _mapStyle,
                    ),
                    if (allPoints.length >= 2)
                      PolylineLayer(
                        polylines: <Polyline>[
                          Polyline(
                            points: allPoints,
                            strokeWidth: 3.5,
                            color: Colors.grey.withValues(alpha: 0.55),
                          ),
                          if (slicePoints.length >= 2) ...[
                            Polyline(
                              points: slicePoints,
                              strokeWidth: 7.5,
                              color: AppThemeTokens.brandDark.withValues(
                                alpha: 0.72,
                              ),
                            ),
                            Polyline(
                              points: slicePoints,
                              strokeWidth: 4.8,
                              color: AppThemeTokens.brandYellow,
                            ),
                          ],
                        ],
                      ),
                    if (slicePoints.isNotEmpty)
                      MarkerLayer(
                        markers: <Marker>[
                          _pinMarker(slicePoints.first, brand.goal, 'S'),
                          if (slicePoints.length > 1)
                            _pinMarker(slicePoints.last, brand.hr, 'F'),
                        ],
                      ),
                  ],
                ),
                Positioned(
                  top: UIConstants.paddingCompact,
                  right: UIConstants.paddingCompact,
                  child: Material(
                    color: theme.cardColor.withValues(alpha: 0.94),
                    elevation: 1,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(color: brand.hairline),
                    ),
                    child: IconButton(
                      tooltip: 'Focus segment',
                      icon: const Icon(Icons.center_focus_strong_rounded),
                      onPressed: _recenterOnSegment,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(UIConstants.paddingStandard),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.activityName,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: analyticsMutedColor(context),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: UIConstants.paddingCompact),
                    SegmentStatsPillRow(stats: stats, brand: brand),
                    const SizedBox(height: UIConstants.paddingMedium),
                    RangeSlider(
                      key: const ValueKey<String>('segment-range-slider'),
                      min: 0,
                      max: maxIdx.toDouble(),
                      divisions: maxIdx,
                      values: RangeValues(
                        _startPos.toDouble(),
                        _endPos.toDouble(),
                      ),
                      activeColor: brand.brand,
                      onChanged: widget.points.length < 2
                          ? null
                          : (values) {
                              var nextStart = values.start.round();
                              var nextEnd = values.end.round();
                              if (nextEnd <= nextStart) {
                                if (nextStart > 0) {
                                  nextStart = nextEnd - 1;
                                } else {
                                  nextEnd = math.min(maxIdx, nextStart + 1);
                                }
                              }
                              setState(() {
                                _startPos = nextStart;
                                _endPos = nextEnd;
                              });
                            },
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        SegmentNudgeControls(
                          label: 'Start #${stats.startStreamIndex}',
                          color: brand.goal,
                          onMinus: _startPos > 0 ? () => _nudgeStart(-1) : null,
                          onPlus: _startPos < _endPos - 1
                              ? () => _nudgeStart(1)
                              : null,
                          keyPrefix: 'segment-start',
                        ),
                        SegmentNudgeControls(
                          label: 'End #${stats.endStreamIndex}',
                          color: brand.hr,
                          onMinus: _endPos > _startPos + 1
                              ? () => _nudgeEnd(-1)
                              : null,
                          onPlus: _endPos < widget.points.length - 1
                              ? () => _nudgeEnd(1)
                              : null,
                          keyPrefix: 'segment-end',
                        ),
                      ],
                    ),
                    const SizedBox(height: UIConstants.paddingMedium),
                    TextFormField(
                      key: const ValueKey<String>('segment-name-field'),
                      controller: _nameController,
                      decoration: const InputDecoration(
                        labelText: 'Segment Name',
                        hintText: 'e.g. Col du Galibier Final 3km',
                      ),
                      textInputAction: TextInputAction.next,
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter a segment name';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: UIConstants.paddingMedium),
                    TextFormField(
                      key: const ValueKey<String>('segment-description-field'),
                      controller: _descriptionController,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                        hintText: 'Landmarks, pacing cues, or wind notes',
                      ),
                      maxLines: 2,
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: UIConstants.paddingCompact),
                      Text(
                        _errorMessage!,
                        style: TextStyle(
                          fontSize: AppThemeTokens.fontSizeCaption,
                          color: brand.hr,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: UIConstants.paddingLarge),
                    AdaptiveButton(
                      key: const ValueKey<String>('segment-submit-button'),
                      label: _isSubmitting ? 'Creating...' : 'Create Segment',
                      expand: true,
                      onPressed: _isSubmitting || widget.points.length < 2
                          ? null
                          : () => unawaited(_submit(stats)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Marker _pinMarker(LatLng point, Color color, String glyph) {
    return Marker(
      point: point,
      width: 24,
      height: 24,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const <BoxShadow>[
            BoxShadow(color: Colors.black26, blurRadius: 3),
          ],
        ),
        child: Text(
          glyph,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}
