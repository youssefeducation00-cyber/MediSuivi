/// Web deployments use the API on the same HTTPS origin by default.
/// Native releases must supply API_BASE_URL at build time.
String resolveApiUrl({
  required String override,
  required bool web,
  required bool release,
  required bool android,
  bool androidEmulator = true,
  required Uri page,
}) {
  if (override.isNotEmpty) return override;
  if (web && release) return page.resolve('/api/v1/').toString();
  return android && androidEmulator && !web
      ? 'http://10.0.2.2:8000/api/v1/'
      : 'http://127.0.0.1:8000/api/v1/';
}

bool validApiRoot(Uri root, {required bool release}) =>
    root.hasAuthority &&
    root.host.isNotEmpty &&
    root.userInfo.isEmpty &&
    !root.hasQuery &&
    !root.hasFragment &&
    (root.scheme == 'https' || (!release && root.scheme == 'http'));
