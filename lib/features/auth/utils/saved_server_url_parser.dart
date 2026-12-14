/// Splits a persisted server URL (e.g. `https://tadej.example.com:8443`) into
/// `(scheme, host)` for `LoginScreen`'s scheme selector and host input, or
/// returns `null` when [rawUrl] is absent or invalid.
({String scheme, String host})? parseSavedServerUrl(String? rawUrl) {
  final trimmed = rawUrl?.trim();
  if (trimmed == null || trimmed.isEmpty) {
    return null;
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null ||
      (uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.host.isEmpty) {
    return null;
  }
  final schemePrefix = '${uri.scheme}://';
  final withoutScheme = trimmed
      .substring(schemePrefix.length)
      .replaceFirst(RegExp(r'/+$'), '');
  if (withoutScheme.isEmpty) {
    return null;
  }
  return (scheme: uri.scheme, host: withoutScheme);
}
