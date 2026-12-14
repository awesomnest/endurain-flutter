/// Recording and companion settings the phone shares with its watch apps:
/// auto-pause configuration, optional heart-rate zone thresholds, and optional
/// Home-LAN direct Wi-Fi upload credentials.
class WatchSettings {
  const WatchSettings({
    required this.autoPauseEnabled,
    required this.autoPauseDelaySeconds,
    this.maxHr,
    this.restingHr,
    this.directUploadUrl,
    this.directUploadApiKey,
    this.passiveHealthEnabled = true,
  });

  final bool autoPauseEnabled;

  /// How long the user stands still before a recording pauses. The Apple
  /// Watch app uses it; Health Services on Wear OS has no configurable delay.
  final int autoPauseDelaySeconds;

  /// Optional maximum heart rate (bpm) used on the watch for HR zone display.
  final int? maxHr;

  /// Optional resting heart rate (bpm) used on the watch for HRR zone display.
  final int? restingHr;

  /// Optional Home-LAN Endurain server base URL for direct watch Wi-Fi upload.
  final String? directUploadUrl;

  /// Optional Endurain `activities:upload` API key for direct watch upload.
  final String? directUploadApiKey;

  /// Whether 24/7 Wear OS passive steps/HR/sleep monitoring is enabled.
  final bool passiveHealthEnabled;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is WatchSettings &&
            other.autoPauseEnabled == autoPauseEnabled &&
            other.autoPauseDelaySeconds == autoPauseDelaySeconds &&
            other.maxHr == maxHr &&
            other.restingHr == restingHr &&
            other.directUploadUrl == directUploadUrl &&
            other.directUploadApiKey == directUploadApiKey &&
            other.passiveHealthEnabled == passiveHealthEnabled);
  }

  @override
  int get hashCode => Object.hash(
    autoPauseEnabled,
    autoPauseDelaySeconds,
    maxHr,
    restingHr,
    directUploadUrl,
    directUploadApiKey,
    passiveHealthEnabled,
  );
}
