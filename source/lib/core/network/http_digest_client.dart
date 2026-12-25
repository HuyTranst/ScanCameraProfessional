import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// HTTP Client hỗ trợ cả Basic Auth và Digest Auth (RFC 2617 / 7616) cho camera IP LAN.
/// Bỏ qua chứng chỉ self-signed trên HTTPS nội bộ LAN và giới hạn timeout để tránh khóa tài khoản.
class HttpDigestClient {
  final Duration timeout;

  HttpDigestClient({this.timeout = const Duration(seconds: 4)});

  http.Client _createClient() {
    final ioClient = HttpClient()
      ..connectionTimeout = timeout
      ..badCertificateCallback = (_, __, ___) => true;
    return IOClient(ioClient);
  }

  Future<http.Response> request({
    required String method,
    required Uri uri,
    String? username,
    String? password,
    Map<String, String>? headers,
    String? body,
  }) async {
    final client = _createClient();
    try {
      final baseHeaders = <String, String>{...?headers};
      final firstResp = await _send(client, method, uri, baseHeaders, body);
      if (firstResp.statusCode != 401 ||
          username == null ||
          username.isEmpty ||
          password == null) {
        return firstResp;
      }

      final wwwAuth = firstResp.headers['www-authenticate'] ?? '';
      if (wwwAuth.toLowerCase().startsWith('digest ')) {
        final authHeader = _buildDigestHeader(
          wwwAuth: wwwAuth,
          method: method.toUpperCase(),
          uriPath: uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path,
          username: username,
          password: password,
        );
        if (authHeader != null) {
          final authHeaders = {...baseHeaders, 'Authorization': authHeader};
          return await _send(client, method, uri, authHeaders, body);
        }
      } else if (wwwAuth.toLowerCase().startsWith('basic ')) {
        final token = base64Encode(utf8.encode('$username:$password'));
        final authHeaders = {...baseHeaders, 'Authorization': 'Basic $token'};
        return await _send(client, method, uri, authHeaders, body);
      }

      return firstResp;
    } finally {
      client.close();
    }
  }

  Future<http.Response> _send(
    http.Client client,
    String method,
    Uri uri,
    Map<String, String> headers,
    String? body,
  ) {
    final upper = method.toUpperCase();
    switch (upper) {
      case 'POST':
        return client.post(uri, headers: headers, body: body).timeout(timeout);
      case 'PUT':
        return client.put(uri, headers: headers, body: body).timeout(timeout);
      case 'DELETE':
        return client.delete(uri, headers: headers, body: body).timeout(timeout);
      default:
        return client.get(uri, headers: headers).timeout(timeout);
    }
  }

  String? _buildDigestHeader({
    required String wwwAuth,
    required String method,
    required String uriPath,
    required String username,
    required String password,
  }) {
    final params = _parseAuthHeader(wwwAuth);
    final realm = params['realm'];
    final nonce = params['nonce'];
    if (realm == null || nonce == null) return null;

    final qop = params['qop'];
    final opaque = params['opaque'];
    final algorithm = (params['algorithm'] ?? 'MD5').toUpperCase();
    final nc = '00000001';
    final cnonce = _randomHex(16);

    String hashFn(String input) {
      if (algorithm.startsWith('SHA-256')) {
        return sha256.convert(utf8.encode(input)).toString();
      }
      return md5.convert(utf8.encode(input)).toString();
    }

    var ha1 = hashFn('$username:$realm:$password');
    if (algorithm.endsWith('-SESS')) {
      ha1 = hashFn('$ha1:$nonce:$cnonce');
    }
    final ha2 = hashFn('$method:$uriPath');

    String response;
    String? selectedQop;
    if (qop != null && qop.split(',').map((e) => e.trim()).contains('auth')) {
      selectedQop = 'auth';
      response = hashFn('$ha1:$nonce:$nc:$cnonce:$selectedQop:$ha2');
    } else {
      response = hashFn('$ha1:$nonce:$ha2');
    }

    final parts = <String>[
      'username="$username"',
      'realm="$realm"',
      'nonce="$nonce"',
      'uri="$uriPath"',
      'response="$response"',
    ];
    if (selectedQop != null) {
      parts.add('qop=$selectedQop');
      parts.add('nc=$nc');
      parts.add('cnonce="$cnonce"');
    }
    if (opaque != null) {
      parts.add('opaque="$opaque"');
    }
    if (params['algorithm'] != null) {
      parts.add('algorithm=${params['algorithm']}');
    }
    return 'Digest ${parts.join(', ')}';
  }

  Map<String, String> _parseAuthHeader(String header) {
    final result = <String, String>{};
    final regex = RegExp(r'(\w+)=(?:"([^"]*)"|([^,\s]*))');
    for (final match in regex.allMatches(header)) {
      final key = match.group(1);
      final val = match.group(2) ?? match.group(3);
      if (key != null && val != null) {
        result[key.toLowerCase()] = val;
      }
    }
    return result;
  }

  String _randomHex(int length) {
    final rng = Random.secure();
    const hex = '0123456789abcdef';
    return List.generate(length, (_) => hex[rng.nextInt(16)]).join();
  }
}
