import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../security/crypto_vault.dart';

class ImouDeviceInfo {
  final String deviceId;
  final String serial;
  final String name;
  final String model;
  final String firmware;
  final bool isOnline;
  final String brand;
  final List<String> abilities;

  const ImouDeviceInfo({
    required this.deviceId,
    required this.serial,
    required this.name,
    required this.model,
    required this.firmware,
    required this.isOnline,
    this.brand = 'Imou',
    this.abilities = const [],
  });
}

class ImouCapabilityRow {
  final String feature;
  final bool cloudSupported;
  final bool lanSupported;
  final String note;

  const ImouCapabilityRow({
    required this.feature,
    required this.cloudSupported,
    required this.lanSupported,
    required this.note,
  });
}

/// Service tích hợp Imou Open Platform / DoLynk API (open.imoulife.com).
/// Sử dụng cơ chế ký MD5 chuẩn: MD5("time:{time},nonce:{nonce},appSecret:{appSecret}").
class ImouDoLynkService {
  static const Map<String, String> dataCenterHosts = {
    'Singapore / APAC (ap-southeast)': 'https://openapi-sg.easy4ip.com/openapi',
    'Europe (eu)': 'https://openapi-eu.easy4ip.com/openapi',
    'USA / Americas (us)': 'https://openapi-us.easy4ip.com/openapi',
    'China (cn)': 'https://openapi.lechange.cn/openapi',
  };

  final CryptoVault vault;
  final Uuid _uuid = const Uuid();

  String baseUrl;
  String appId;
  String appSecret;
  String? accessToken;
  DateTime? tokenExpiry;

  ImouDoLynkService({
    required this.vault,
    this.baseUrl = 'https://openapi-sg.easy4ip.com/openapi',
    this.appId = '',
    this.appSecret = '',
    this.accessToken,
  });

  /// Bảng ma trận tính năng Supported / Not Supported theo tài liệu open.imoulife.com & DoLynk Care.
  static List<ImouCapabilityRow> getCapabilityMatrix(String model) {
    final upper = model.toUpperCase();
    final isPtz = upper.contains('RANGER') ||
        upper.contains('CRUISER') ||
        upper.contains('IPC-A') ||
        upper.contains('IPC-S');
    return [
      const ImouCapabilityRow(
        feature: 'Authentication / AccessToken',
        cloudSupported: true,
        lanSupported: true,
        note: 'POST /openapi/accessToken (MD5 sign)',
      ),
      const ImouCapabilityRow(
        feature: 'Danh sách thiết bị / Online / Firmware',
        cloudSupported: true,
        lanSupported: true,
        note: 'deviceBaseList / deviceOnline + DHIP 37810',
      ),
      const ImouCapabilityRow(
        feature: 'Reboot thiết bị',
        cloudSupported: true,
        lanSupported: true,
        note: 'POST /openapi/restartDevice hoặc CGI reboot',
      ),
      const ImouCapabilityRow(
        feature: 'Lật hình (Frame Reverse)',
        cloudSupported: true,
        lanSupported: true,
        note: 'frameReverseStatus / modifyFrameReverseStatus',
      ),
      const ImouCapabilityRow(
        feature: 'Chế độ ban đêm (Night Vision / IR)',
        cloudSupported: true,
        lanSupported: true,
        note: 'getNightVisionMode / setNightVisionMode',
      ),
      const ImouCapabilityRow(
        feature: 'Chụp ảnh nhanh (Snapshot)',
        cloudSupported: true,
        lanSupported: true,
        note: 'setDeviceSnapEnhanced / setDeviceSnap',
      ),
      ImouCapabilityRow(
        feature: 'Điều khiển PTZ',
        cloudSupported: isPtz,
        lanSupported: isPtz,
        note: isPtz ? 'Hỗ trợ trên dòng Ranger / Cruiser' : 'Model cố định không hỗ trợ PTZ',
      ),
      const ImouCapabilityRow(
        feature: 'Đổi IP / Subnet / Gateway / DHCP / DNS',
        cloudSupported: false,
        lanSupported: true,
        note: 'Cloud API không sửa IP LAN; thực hiện qua DHIP/CGI/ONVIF',
      ),
      const ImouCapabilityRow(
        feature: 'Đổi Port HTTP / RTSP',
        cloudSupported: false,
        lanSupported: true,
        note: 'Thực hiện trực tiếp qua LAN CGI/ONVIF',
      ),
      const ImouCapabilityRow(
        feature: 'Đổi mật khẩu thiết bị',
        cloudSupported: true,
        lanSupported: true,
        note: 'device.password.set (Cloud) hoặc userManager.cgi (LAN)',
      ),
    ];
  }

  Future<void> loadSavedCredentials() async {
    final creds = await vault.readImouCredentials();
    if (creds == null) return;
    baseUrl = (creds['baseUrl'] as String?) ?? baseUrl;
    appId = (creds['appId'] as String?) ?? '';
    appSecret = (creds['appSecret'] as String?) ?? '';
    accessToken = creds['accessToken'] as String?;
    final exp = creds['tokenExpiry'] as String?;
    if (exp != null) tokenExpiry = DateTime.tryParse(exp);
  }

  Future<void> saveCredentials() async {
    await vault.saveImouCredentials({
      'baseUrl': baseUrl,
      'appId': appId,
      'appSecret': appSecret,
      'accessToken': accessToken ?? '',
      'tokenExpiry': tokenExpiry?.toIso8601String() ?? '',
    });
  }

  Map<String, dynamic> _buildEnvelope(Map<String, dynamic> params) {
    final time = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final nonce = _randomHex(16);
    final rawSign = 'time:$time,nonce:$nonce,appSecret:$appSecret';
    final sign = md5.convert(utf8.encode(rawSign)).toString();

    return {
      'id': _uuid.v4(),
      'system': {
        'ver': '1.0',
        'appId': appId,
        'sign': sign,
        'time': time,
        'nonce': nonce,
      },
      'params': params,
    };
  }

  Future<Map<String, dynamic>> _postApi(String method, Map<String, dynamic> params) async {
    final cleanBase = baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;
    final uri = Uri.parse('$cleanBase/$method');
    final body = jsonEncode(_buildEnvelope(params));
    final resp = await http
        .post(uri, headers: {'Content-Type': 'application/json'}, body: body)
        .timeout(const Duration(seconds: 10));

    if (resp.statusCode != 200) {
      throw Exception('HTTP ${resp.statusCode}: ${resp.body}');
    }
    final decoded = jsonDecode(resp.body) as Map<String, dynamic>;
    final result = decoded['result'] as Map<String, dynamic>?;
    if (result == null) {
      throw Exception('Phản hồi không hợp lệ từ Imou OpenAPI');
    }
    final code = result['code']?.toString() ?? '';
    if (code != '0') {
      throw Exception('Imou API Error [$code]: ${result['msg'] ?? 'Unknown'}');
    }
    return (result['data'] as Map<String, dynamic>?) ?? {};
  }

  /// Lấy Access Token (`POST /openapi/accessToken`).
  Future<String> authenticate({
    required String appId,
    required String appSecret,
    String? customBaseUrl,
  }) async {
    this.appId = appId.trim();
    this.appSecret = appSecret.trim();
    if (customBaseUrl != null && customBaseUrl.isNotEmpty) {
      baseUrl = customBaseUrl.trim();
    }

    final data = await _postApi('accessToken', {});
    final token = (data['accessToken'] as String?) ?? '';
    if (token.isEmpty) {
      throw Exception('Không nhận được accessToken từ server.');
    }
    accessToken = token;
    final expireSec = (data['expireTime'] as int?) ?? 86400;
    tokenExpiry = DateTime.now().add(Duration(seconds: expireSec));
    await saveCredentials();
    return token;
  }

  Future<String> _ensureToken() async {
    if (accessToken != null &&
        accessToken!.isNotEmpty &&
        tokenExpiry != null &&
        tokenExpiry!.isAfter(DateTime.now().add(const Duration(minutes: 5)))) {
      return accessToken!;
    }
    return authenticate(appId: appId, appSecret: appSecret, customBaseUrl: baseUrl);
  }

  /// Lấy danh sách thiết bị qua `deviceBaseList`.
  Future<List<ImouDeviceInfo>> fetchDeviceList({int limit = 50}) async {
    final token = await _ensureToken();
    final data = await _postApi('deviceBaseList', {
      'token': token,
      'bindId': -1,
      'limit': limit,
      'type': 'bindAndShare',
      'needApInfo': false,
    });

    final list = (data['deviceList'] as List?) ?? [];
    return list.whereType<Map<String, dynamic>>().map((d) {
      final status = (d['status']?.toString() ?? '').toLowerCase();
      return ImouDeviceInfo(
        deviceId: (d['deviceId'] as String?) ?? '',
        serial: (d['deviceId'] as String?) ?? '',
        name: (d['name'] as String?) ?? 'Imou Camera',
        model: (d['deviceModel'] as String?) ?? (d['modelName'] as String?) ?? 'Unknown',
        firmware: (d['version'] as String?) ?? '',
        isOnline: status == 'online' || status == '1' || status == 'true',
        brand: (d['brand'] as String?) ?? 'Imou',
        abilities: ((d['ability'] as String?) ?? '').split(',').where((e) => e.isNotEmpty).toList(),
      );
    }).toList();
  }

  Future<void> restartDevice(String deviceId) async {
    final token = await _ensureToken();
    await _postApi('restartDevice', {'token': token, 'deviceId': deviceId});
  }

  Future<void> setNightVisionMode(String deviceId, String channelId, String mode) async {
    final token = await _ensureToken();
    await _postApi('setNightVisionMode', {
      'token': token,
      'deviceId': deviceId,
      'channelId': channelId,
      'mode': mode,
    });
  }

  Future<void> setFrameReverse(String deviceId, String channelId, String direction) async {
    final token = await _ensureToken();
    await _postApi('modifyFrameReverseStatus', {
      'token': token,
      'deviceId': deviceId,
      'channelId': channelId,
      'direction': direction, // normal / reverse
    });
  }

  Future<String?> captureSnapshot(String deviceId, String channelId) async {
    final token = await _ensureToken();
    final data = await _postApi('setDeviceSnapEnhanced', {
      'token': token,
      'deviceId': deviceId,
      'channelId': channelId,
    });
    return data['url'] as String?;
  }

  String _randomHex(int len) {
    final rng = Random.secure();
    const hex = '0123456789abcdef';
    return List.generate(len, (_) => hex[rng.nextInt(16)]).join();
  }
}
