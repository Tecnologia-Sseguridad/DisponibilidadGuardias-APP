import 'dart:html' as html;
String? webAuthorizationCode() => html.window.location.href.contains('?code=') ? Uri.base.queryParameters['code'] : null;
void startWebAuthorization(String url) { html.window.location.href = url; }
void clearWebAuthorizationCode() { html.window.history.replaceState(null, '', '/'); }
