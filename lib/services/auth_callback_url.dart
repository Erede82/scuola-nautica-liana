/// Pulizia href dei callback Auth. Nessun import web: usabile nei test VM.
String stripAuthCallbackFromHref(String href) {
  final uri = Uri.parse(href);
  final query = Map<String, String>.from(uri.queryParameters);
  const drop = <String>{
    'liana_auth',
    'code',
    'access_token',
    'refresh_token',
    'expires_in',
    'expires_at',
    'token_type',
    'type',
    'error',
    'error_code',
    'error_description',
    'provider_token',
    'provider_refresh_token',
  };
  query.removeWhere((key, _) => drop.contains(key.toLowerCase()));
  var fragment = uri.fragment;
  final fragmentLower = fragment.toLowerCase();
  final fragmentIsAuth =
      fragmentLower.contains('access_token') ||
      fragmentLower.contains('refresh_token') ||
      fragmentLower.contains('type=recovery') ||
      fragmentLower.contains('type=invite') ||
      fragmentLower.contains('type=signup') ||
      fragmentLower.contains('type%3drecovery') ||
      fragmentLower.contains('type%3dinvite') ||
      fragmentLower.contains('type%3dsignup') ||
      fragmentLower.contains('error_description');
  if (fragmentIsAuth) {
    fragment = '/';
  }
  final cleaned = Uri(
    scheme: uri.scheme,
    userInfo: uri.userInfo,
    host: uri.host,
    port: uri.hasPort ? uri.port : null,
    path: uri.path.isEmpty ? '/' : uri.path,
    queryParameters: query.isEmpty ? null : query,
    fragment: fragment.isEmpty ? null : fragment,
  );
  return cleaned.toString();
}
