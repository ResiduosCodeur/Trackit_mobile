import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';

typedef Json = Map<String, dynamic>;
List<Json> rows(dynamic value) => (value as List).cast<Json>();

class ApiError implements Exception {
  final String message;
  final int status;
  const ApiError(this.message, [this.status = 0]);
  @override
  String toString() => message;
}

class GoogleUsernameRequired extends ApiError {
  final String? hint;
  const GoogleUsernameRequired([this.hint])
    : super(hint ?? 'Choose your username.');
}

void _checkGoogleUsername(dynamic redirect) {
  if (redirect is! String) return;
  switch (Uri.tryParse(redirect)?.queryParameters['error']) {
    case 'UsernameRequired':
      throw const GoogleUsernameRequired();
    case 'UsernameTaken':
      throw const GoogleUsernameRequired(
        'That username is taken. Choose another.',
      );
  }
}

class TrackApi {
  final Uri site;
  Uri get linkSite {
    const configured = String.fromEnvironment('TRACKIT_LINK_URL');
    return configured.isEmpty ? site : Uri.parse(configured);
  }

  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15);
  final _storage = const FlutterSecureStorage();
  final Map<String, String> _cookies = {};
  Future<void>? _googleInit;
  void Function()? onExpired;
  TrackApi(this.site) {
    final local =
        kDebugMode && site.scheme == 'http' && site.host == '127.0.0.1';
    if ((!local && site.scheme != 'https') ||
        site.host.isEmpty ||
        site.userInfo.isNotEmpty ||
        !['', '/'].contains(site.path) ||
        site.hasQuery ||
        site.hasFragment) {
      throw const ApiError('TRACKIT_URL must be an HTTPS site root.');
    }
  }
  String get _key => 'trackit.session.${site.origin}';
  bool _session(String name) =>
      RegExp(r'^(__Secure-)?next-auth\.session-token(\.\d+)?$').hasMatch(name);
  Future<bool> restore() async {
    final raw = await _storage.read(key: _key);
    if (raw != null) _cookies.addAll(Map<String, String>.from(jsonDecode(raw)));
    return _cookies.keys.any(_session);
  }

  Future<void> clear() async {
    _cookies.clear();
    await _storage.delete(key: _key);
  }

  Future<dynamic> request(
    String path, {
    String method = 'GET',
    Json? body,
    bool form = false,
  }) async {
    // An idle USB tunnel may close a keep-alive connection between requests.
    for (var attempt = 0; ; attempt++) {
      try {
        return await _send(path, method, body, form);
      } on HttpException {
        if (method == 'GET' && attempt == 0) continue;
        throw ApiError(_connectionMessage);
      } on SocketException {
        throw ApiError(_connectionMessage);
      }
    }
  }

  String get _connectionMessage => site.host == '127.0.0.1'
      ? 'Could not reach your local TrackIt server. Check the USB connection and that the website server is running.'
      : 'Could not reach TrackIt. Check your connection and try again.';

  Future<dynamic> _send(
    String path,
    String method,
    Json? body,
    bool form,
  ) async {
    final uri = site.resolve(path);
    if (uri.origin != site.origin || !uri.path.startsWith('/api/')) {
      throw const ApiError('Invalid API address.');
    }
    try {
      final req = await _client.openUrl(method, uri);
      req.followRedirects = false;
      req.headers.set('Accept', 'application/json');
      req.headers.set('Origin', site.origin);
      for (final entry in _cookies.entries) {
        req.cookies.add(Cookie(entry.key, entry.value));
      }
      if (body != null) {
        req.headers.contentType = form
            ? ContentType(
                'application',
                'x-www-form-urlencoded',
                charset: 'utf-8',
              )
            : ContentType.json;
        req.write(
          form
              ? Uri(queryParameters: body.cast<String, String>()).query
              : jsonEncode(body),
        );
      }
      final res = await req.close().timeout(const Duration(seconds: 30));
      var changed = false;
      for (final cookie in res.cookies) {
        if (cookie.value.isEmpty ||
            cookie.maxAge == 0 ||
            (cookie.expires?.isBefore(DateTime.now()) ?? false)) {
          _cookies.remove(cookie.name);
        } else {
          _cookies[cookie.name] = cookie.value;
        }
        changed |= _session(cookie.name);
      }
      if (changed) {
        await _storage.write(
          key: _key,
          value: jsonEncode(
            Map.fromEntries(_cookies.entries.where((e) => _session(e.key))),
          ),
        );
      }
      final raw = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 30));
      dynamic data;
      try {
        data = jsonDecode(raw);
      } on FormatException {
        data = null;
      }
      if (res.statusCode == 401 && !path.startsWith('/api/auth/')) {
        await clear();
        onExpired?.call();
        throw const ApiError(
          'Your session expired. Please sign in again.',
          401,
        );
      }
      if (res.statusCode < 200 || res.statusCode >= 300 || data == null) {
        if (path == '/api/auth/callback/mobile-google' && data is Map) {
          _checkGoogleUsername(data['url']);
        }
        if (data is Map && data['error'] is String) {
          throw ApiError(data['error'], res.statusCode);
        }
        if (res.statusCode == 404 && path.startsWith('/api/mobile/')) {
          throw const ApiError(
            'The TrackIt server needs the mobile API update.',
          );
        }
        throw ApiError(
          'TrackIt could not complete the request (HTTP ${res.statusCode}).',
          res.statusCode,
        );
      }
      return data;
    } on TimeoutException {
      throw const ApiError('Request timed out. Refresh to check the result.');
    }
  }

  Future<void> login(String provider, Map<String, String> credentials) async {
    final token = (await request('/api/auth/csrf'))['csrfToken'];
    dynamic callback;
    try {
      callback = await request(
        '/api/auth/callback/$provider',
        method: 'POST',
        form: true,
        body: {
          ...credentials,
          'csrfToken': token,
          'callbackUrl': site.resolve('/dashboard').toString(),
          'json': 'true',
        },
      );
    } on ApiError catch (error) {
      if (provider == 'credentials' && error.status == 401) {
        throw const ApiError('Incorrect email, username, or password.');
      }
      rethrow;
    }
    final target = Uri.tryParse(callback['url']?.toString() ?? '');
    if (provider == 'mobile-google') _checkGoogleUsername(callback['url']);
    if (target?.queryParameters.containsKey('error') == true ||
        !_cookies.keys.any(_session)) {
      throw ApiError(
        provider == 'credentials'
            ? 'Incorrect email, username, or password.'
            : 'Google could not sign you in.',
      );
    }
  }

  Future<void> loginGoogle(String token, {String? username}) =>
      login('mobile-google', {
        'idToken': token,
        'chooseUsername': 'true',
        'username': ?username,
      });

  Future<String> googleToken() async {
    const webId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
    const iosId = String.fromEnvironment('GOOGLE_IOS_CLIENT_ID');
    final google = GoogleSignIn.instance;
    _googleInit ??= google.initialize(
      serverClientId: webId.isEmpty
          ? (await request('/api/mobile/config'))['googleWebClientId']
          : webId,
      clientId: Platform.isIOS && iosId.isNotEmpty ? iosId : null,
    );
    await _googleInit;
    final account = await google.authenticate();
    final token = account.authentication.idToken;
    if (token == null) {
      throw const ApiError('Google could not verify this account.');
    }
    return token;
  }

  Future<void> signOut() async {
    final csrf = (await request('/api/auth/csrf'))['csrfToken'];
    await request(
      '/api/auth/signout',
      method: 'POST',
      form: true,
      body: {'csrfToken': csrf, 'json': 'true'},
    );
    await clear();
  }
}
