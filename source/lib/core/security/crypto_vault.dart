import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// Quản lý khóa mã hóa trên Android Keystore và iOS Keychain,
/// cung cấp mã hóa AES-256 và xác thực sinh trắc học cho Password Manager.
class CryptoVault {
  static const _masterKeyStorageKey = 'scancamera_pro_aes_master_key_v1';
  static const _imouCredsKey = 'scancamera_pro_imou_creds_v1';

  final FlutterSecureStorage _secureStorage;
  final LocalAuthentication _localAuth;
  enc.Key? _cachedKey;

  CryptoVault({
    FlutterSecureStorage? secureStorage,
    LocalAuthentication? localAuth,
  })  : _secureStorage = secureStorage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            ),
        _localAuth = localAuth ?? LocalAuthentication();

  Future<enc.Key> _getOrCreateMasterKey() async {
    if (_cachedKey != null) return _cachedKey!;
    String? stored = await _secureStorage.read(key: _masterKeyStorageKey);
    if (stored == null || stored.isEmpty) {
      final rng = Random.secure();
      final bytes = Uint8List.fromList(List<int>.generate(32, (_) => rng.nextInt(256)));
      stored = base64Encode(bytes);
      await _secureStorage.write(key: _masterKeyStorageKey, value: stored);
    }
    _cachedKey = enc.Key.fromBase64(stored);
    return _cachedKey!;
  }

  /// Mã hóa plaintext bằng AES-256-CBC với IV ngẫu nhiên.
  Future<String> encryptText(String plaintext) async {
    if (plaintext.isEmpty) return '';
    final key = await _getOrCreateMasterKey();
    final iv = enc.IV.fromSecureRandom(16);
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
    final encrypted = encrypter.encrypt(plaintext, iv: iv);
    return '${iv.base64}:${encrypted.base64}';
  }

  /// Giải mã chuỗi AES-256-CBC.
  Future<String> decryptText(String cipherPayload) async {
    if (cipherPayload.isEmpty) return '';
    final parts = cipherPayload.split(':');
    if (parts.length != 2) return '';
    try {
      final key = await _getOrCreateMasterKey();
      final iv = enc.IV.fromBase64(parts[0]);
      final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
      return encrypter.decrypt64(parts[1], iv: iv);
    } catch (_) {
      return '';
    }
  }

  Future<void> saveSecureValue(String key, String value) =>
      _secureStorage.write(key: key, value: value);

  Future<String?> readSecureValue(String key) => _secureStorage.read(key: key);

  Future<void> saveImouCredentials(Map<String, dynamic> creds) async {
    final encrypted = await encryptText(jsonEncode(creds));
    await _secureStorage.write(key: _imouCredsKey, value: encrypted);
  }

  Future<Map<String, dynamic>?> readImouCredentials() async {
    final raw = await _secureStorage.read(key: _imouCredsKey);
    if (raw == null || raw.isEmpty) return null;
    final decrypted = await decryptText(raw);
    if (decrypted.isEmpty) return null;
    try {
      return jsonDecode(decrypted) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<bool> canUseBiometrics() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      return canCheck || isSupported;
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticateBiometric({
    String reason = 'Xác thực để mở khóa Default Password Manager',
  }) async {
    try {
      final supported = await canUseBiometrics();
      if (!supported) return true;
      return await _localAuth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
        ),
      );
    } catch (_) {
      return false;
    }
  }

  /// Tạo mật khẩu mạnh ngẫu nhiên đạt chuẩn camera Dahua/Hikvision/ONVIF (chữ hoa, thường, số, ký tự đặc biệt).
  static String generateStrongPassword({int length = 12}) {
    const upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    const lower = 'abcdefghijkmnopqrstuvwxyz';
    const digits = '23456789';
    const symbols = '@#%*!_-';
    final all = upper + lower + digits + symbols;
    final rng = Random.secure();

    final chars = <String>[
      upper[rng.nextInt(upper.length)],
      lower[rng.nextInt(lower.length)],
      digits[rng.nextInt(digits.length)],
      symbols[rng.nextInt(symbols.length)],
    ];
    while (chars.length < length) {
      chars.add(all[rng.nextInt(all.length)]);
    }
    chars.shuffle(rng);
    return chars.join();
  }
}
