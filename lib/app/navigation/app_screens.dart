import 'package:endurain/app/app_services.dart';
import 'package:endurain/app/navigation/account_screens.dart';
import 'package:endurain/features/activity/controllers/auto_pause_settings_controller.dart';
import 'package:endurain/features/activity/controllers/start_countdown_settings_controller.dart';
import 'package:endurain/features/activity/screens/activity_details_screen.dart';
import 'package:endurain/features/activity/screens/activity_history_screen.dart';
import 'package:endurain/features/activity/screens/audio_announcement_settings_screen.dart';
import 'package:endurain/features/activity/screens/auto_pause_settings_screen.dart';
import 'package:endurain/features/activity/screens/start_countdown_settings_screen.dart';
import 'package:endurain/features/activity/widgets/activity_recording_overlay.dart';
import 'package:endurain/features/analytics/screens/analytics_screen.dart';
import 'package:endurain/features/analytics/screens/athlete_zones_screen.dart';
import 'package:endurain/features/auth/controllers/account_deletion_controller.dart';
import 'package:endurain/features/auth/controllers/login_controller.dart';
import 'package:endurain/features/auth/controllers/sign_up_controller.dart';
import 'package:endurain/features/auth/screens/delete_account_screen.dart';
import 'package:endurain/features/auth/screens/login_screen.dart';
import 'package:endurain/features/auth/services/auth_coordinator.dart';
import 'package:endurain/features/auth/services/sign_up_service.dart';
import 'package:endurain/features/feed/screens/feed_screen.dart';
import 'package:endurain/features/feed/screens/immich_settings_screen.dart';
import 'package:endurain/features/health/screens/health_sync_screen.dart';
import 'package:endurain/features/map/controllers/tile_server_settings_controller.dart';
import 'package:endurain/features/map/screens/map_screen.dart';
import 'package:endurain/features/map/screens/tile_server_settings_screen.dart';
import 'package:endurain/features/sensors/models/sensor_bluetooth_state.dart';
import 'package:endurain/features/sensors/screens/sensor_settings_screen.dart';
import 'package:endurain/features/settings/controllers/settings_controller.dart';
import 'package:endurain/features/settings/models/bluetooth_access_state.dart';
import 'package:endurain/features/settings/repositories/server_settings_repository.dart';
import 'package:endurain/features/settings/screens/appearance_settings_screen.dart';
import 'package:endurain/features/settings/screens/device_access_screen.dart';
import 'package:endurain/features/settings/screens/diagnostics_screen.dart';
import 'package:endurain/features/settings/screens/language_settings_screen.dart';
import 'package:endurain/features/settings/screens/server_settings_screen.dart';
import 'package:endurain/features/settings/screens/settings_destinations.dart';
import 'package:endurain/features/settings/screens/settings_screen.dart';
import 'package:endurain/features/settings/screens/units_settings_screen.dart';
import 'package:endurain/features/updates/screens/app_updates_screen.dart';
import 'package:endurain/features/updates/widgets/update_available_banner.dart';
import 'package:endurain/features/watch/screens/watch_settings_screen.dart';
import 'package:endurain/shared/adaptive/adaptive.dart';
import 'package:material_ui/material_ui.dart';

/// Builds every screen the app shows, handing each only the dependencies it
/// declares.
///
/// This is the one place screens meet [AppServices]: a screen's constructor
/// lists what it really uses (a controller, a repository, a factory), so a
/// feature never reaches into the whole service graph. Wiring a new
/// dependency into a screen means editing it here, not the screen.
class AppScreens {
  const AppScreens(this._services);

  final AppServices _services;

  AccountScreens get _accountScreens => AccountScreens(_services);

  /// Listenable notifying when an active recording starts or finishes, so the
  /// bottom-center Record button can reflect live recording status.
  Listenable get recordingStateListenable =>
      _services.activity.recordingController;

  /// Whether an activity recording is currently running.
  bool get isRecordingActive => _services.activity.hasRecordingInProgress();

  /// The Activities & Followers landing feed tab.
  Widget feed(
    BuildContext context, {
    required bool isGuest,
    VoidCallback? onSignIn,
  }) {
    final accountScreens = _accountScreens;
    return FeedScreen(
      createController: _services.feed.createFeedController,
      createDetailController: _services.feed.createDetailController,
      createEditController: _services.feed.createEditController,
      analyticsService: _services.analytics.service,
      mapSettingsRepository: _services.createMapSettingsRepository(),
      urlLauncher: _services.infra.urlLauncher,
      topBanner: UpdateAvailableBanner(
        controller: _services.updates.controller,
        watchController: _services.updates.watchController,
        onOpenUpdates: () => adaptivePush<void>(context, appUpdates),
      ),
      isGuest: isGuest,
      onSignIn: onSignIn,
      onOpenLocalHistory: () => adaptivePush<void>(context, activityHistory),
      onOpenNotifications: isGuest
          ? null
          : () => adaptivePush<void>(context, accountScreens.notifications),
      loadUnreadNotificationsCount: isGuest
          ? null
          : _services.account.loadUnreadNotificationsCount,
    );
  }

  /// The live GPS recording map route opened from the bottom-center FAB.
  Widget recordMap(BuildContext context, {required VoidCallback onBack}) {
    return Stack(
      children: [
        map(context),
        Positioned(
          top: 0,
          left: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Material(
                color: Theme.of(context).colorScheme.surface
                    .withValues(alpha: 0.92),
                shape: const CircleBorder(),
                elevation: 3,
                child: IconButton(
                  tooltip: 'Back to Activities',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: onBack,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The map view with the recording overlay laid over it.
  Widget map(BuildContext context) {
    final activity = _services.activity;
    return MapScreen(
      activityController: activity.recordingController,
      locationService: _services.infra.location,
      urlLauncher: _services.infra.urlLauncher,
      mapSettings: _services.createMapSettingsRepository(),
      sensorServices: _services.sensors.services,
      // The real app resumes a recording the OS killed mid-activity.
      recoverActiveRecordingOnOpen: true,
      recordingOverlayBuilder:
          (
            context,
            controller, {
            required trailingReservedWidth,
            required docked,
          }) => ActivityRecordingOverlay(
            controller: controller,
            trailingReservedWidth: trailingReservedWidth,
            docked: docked,
            startCountdownSettings: activity.startCountdownSettings,
            startCountdownPlatform: activity.startCountdownPlatform,
            readAudioAnnouncementSettings: () =>
                activity.audioAnnouncementSettingsController.settings,
            historyBuilder: activityHistory,
          ),
    );
  }

  /// The analytics tab showing Elevate training load, zones, progressions,
  /// heatmap, private segments, and yearly rewind.
  Widget analytics(BuildContext context) {
    final accountScreens = _accountScreens;
    return AnalyticsScreen(
      createController: _services.analytics.createController,
      mapSettingsRepository: _services.createMapSettingsRepository(),
      urlLauncher: _services.infra.urlLauncher,
      onOpenSummary: () => adaptivePush<void>(context, accountScreens.summary),
      onOpenGoals: () => adaptivePush<void>(context, accountScreens.goals),
      onOpenWellness: () =>
          adaptivePush<void>(context, accountScreens.wellness),
    );
  }

  /// The in-app GitHub Releases updater screen for phone and Wear OS.
  Widget appUpdates(BuildContext context) {
    return AppUpdatesScreen(
      controller: _services.updates.controller,
      watchController: _services.updates.watchController,
      urlLauncher: _services.infra.urlLauncher,
    );
  }

  /// The settings tab. [onLogout] is forwarded to the server settings page,
  /// [onSignIn] is what a guest's "connect a server" entry does.
  Widget settings(
    BuildContext context, {
    required bool isGuest,
    VoidCallback? onLogout,
    VoidCallback? onSignIn,
  }) {
    final infra = _services.infra;
    final updates = _services.updates;
    return SettingsScreen(
      destinations: _settingsDestinations(onLogout),
      localeController: infra.localeController,
      themeModeController: infra.themeModeController,
      urlLauncherService: infra.urlLauncher,
      healthSyncEnabled: _services.config.healthSyncEnabled,
      isGuest: isGuest,
      onSignIn: onSignIn,
      updateBadgeListenable: updates.badgeListenable,
      hasUpdateBadge: () => updates.hasAnyUpdateBadge,
      createController: () => SettingsController(
        packageInfoService: infra.packageInfo,
        secureStorage: infra.secureStorage,
        connectionChanges: _services.connectionChanges,
      ),
    );
  }

  /// The login route.
  Widget login({VoidCallback? onLoginSuccess, VoidCallback? onCancel}) {
    final infra = _services.infra;
    final auth = _services.auth;
    return LoginScreen(
      onLoginSuccess: onLoginSuccess,
      onCancel: onCancel,
      urlLauncherService: infra.urlLauncher,
      createSignUpController: (serverUrl, settings) => SignUpController(
        signUpService: SignUpService(
          http: auth.http,
          config: _services.config,
          endpoints: infra.endpoints,
        ),
        serverUrl: serverUrl,
        serverSettings: settings,
      ),
      createController: () => LoginController(
        authCoordinator: AuthCoordinator(
          authService: auth.service,
          ssoService: auth.sso,
          serverSettingsService: auth.serverSettings,
        ),
        appLinksService: infra.appLinks,
        saveServerSettings: _services
            .createMapSettingsRepository()
            .saveFromServerSettings,
        loadSavedServerUrl: infra.secureStorage.getServerUrl,
        loadSavedUsername: infra.secureStorage.getUsername,
        config: _services.config,
        diagnostics: infra.diagnostics,
      ),
    );
  }

  /// The local activity history, opened from the Uploads tab, Settings, and
  /// from a finished recording.
  Widget activityHistory(BuildContext context) {
    return ActivityHistoryScreen(
      urlLauncher: _services.infra.urlLauncher,
      createController: _services.createLocalActivityHistoryController,
      uploadQueue: _services.activity.uploadQueue,
      mapSettingsRepository: _services.createMapSettingsRepository(),
    );
  }

  /// Maps the sensors feature's Bluetooth state onto what the Device access
  /// screen shows, so `settings` never imports `sensors`.
  Future<BluetoothAccessState> _bluetoothAccess(
    Future<SensorBluetoothState> Function() read,
  ) async {
    return switch (await read()) {
      SensorBluetoothState.ready => BluetoothAccessState.ready,
      SensorBluetoothState.off => BluetoothAccessState.off,
      SensorBluetoothState.unauthorized => BluetoothAccessState.blocked,
      SensorBluetoothState.unsupported => BluetoothAccessState.unavailable,
      SensorBluetoothState.unknown => BluetoothAccessState.notDetermined,
    };
  }

  SettingsDestinations _settingsDestinations(VoidCallback? onLogout) {
    final infra = _services.infra;
    final activity = _services.activity;
    final sensors = _services.sensors;
    final health = _services.health;
    final healthSyncEnabled = _services.config.healthSyncEnabled;
    final accountScreens = _accountScreens;

    return SettingsDestinations(
      serverSettings: (context) => ServerSettingsScreen(
        onLogout: onLogout,
        repository: ServerSettingsRepository(
          storage: infra.secureStorage,
          authService: _services.auth.service,
          logoutAndDeleteLocalData:
              _services.localDataDeletion.signOutAndDelete,
        ),
        deleteAccount: onLogout == null
            ? null
            : (context) => DeleteAccountScreen(
                urlLauncherService: infra.urlLauncher,
                onAccountDeleted: onLogout,
                createController: () => AccountDeletionController(
                  service: _services.auth.accountDeletion,
                  isRecordingInProgress: activity.hasRecordingInProgress,
                  signOutAndDeleteLocalData:
                      _services.localDataDeletion.signOutAndDelete,
                ),
              ),
      ),
      profile: accountScreens.profile,
      security: accountScreens.security,
      notifications: accountScreens.notifications,
      wellness: accountScreens.wellness,
      summary: accountScreens.summary,
      goals: accountScreens.goals,
      appearance: (context) =>
          AppearanceSettingsScreen(controller: infra.themeModeController),
      appUpdates: appUpdates,
      athleteZones: (context) => AthleteZonesScreen(
        createController: _services.analytics.createController,
      ),
      language: (context) =>
          LanguageSettingsScreen(localeController: infra.localeController),
      units: (context) =>
          UnitsSettingsScreen(controller: infra.measurementSystemController),
      tileServer: (context) => TileServerSettingsScreen(
        createController: () => TileServerSettingsController(
          repository: _services.createMapSettingsRepository(),
          config: _services.config,
          loadServerUrl: infra.secureStorage.getServerUrl,
        ),
      ),
      startCountdown: (context) => StartCountdownSettingsScreen(
        createController: () => StartCountdownSettingsController(
          repository: activity.startCountdownSettings,
        ),
      ),
      autoPause: (context) => AutoPauseSettingsScreen(
        createController: () => AutoPauseSettingsController(
          repository: activity.autoPauseSettings,
          onSaved: _services.watch.companion.publishSettings,
        ),
      ),
      audioAnnouncements: (context) => AudioAnnouncementSettingsScreen(
        controller: activity.audioAnnouncementSettingsController,
      ),
      sensors: (context) => SensorSettingsScreen(
        heartRateService: sensors.heartRate,
        powerService: sensors.power,
        cadenceService: sensors.cadence,
        openAppSettings: infra.location.openAppSettings,
      ),
      watch: (context) => WatchSettingsScreen(
        createController: _services.watch.createSettingsController,
        onOpenWellness: () =>
            adaptivePush<void>(context, accountScreens.wellness),
        watchUpdateListenable: _services.updates.watchController,
        isWatchUpdateAvailable: () =>
            _services.updates.watchController.isWatchOutdated,
        watchTargetVersionTag: () =>
            _services.updates.watchController.targetVersionTag,
        onOpenUpdates: () => adaptivePush<void>(context, appUpdates),
      ),
      integrations: accountScreens.integrations,
      immich: (context) => ImmichSettingsScreen(
        createController: _services.feed.createImmichSettingsController,
      ),
      healthSync: (context) => HealthSyncScreen(
        createController: health.createSyncController,
        // Standalone (not beside a history list), so it owns its controller.
        activityDetailsBuilder: (context, recordId) => ActivityDetailsScreen(
          recordId: recordId,
          urlLauncher: infra.urlLauncher,
          createController: _services.createLocalActivityHistoryController,
        ),
      ),
      bulkImport: accountScreens.bulkImport,
      activityHistory: activityHistory,
      deviceAccess: (context) => DeviceAccessScreen(
        locationService: infra.location,
        createHealthController: health.createSyncController,
        healthSyncEnabled: healthSyncEnabled,
        checkBluetoothAccess: () =>
            _bluetoothAccess(sensors.heartRate.currentBluetoothState),
        requestBluetoothAccess: () async {
          await sensors.heartRate.ensurePermissions();
          return _bluetoothAccess(sensors.heartRate.currentBluetoothState);
        },
      ),
      diagnostics: (context) => DiagnosticsScreen(
        diagnostics: infra.diagnostics,
        crashReporting: infra.crashReporting,
      ),
    );
  }
}
