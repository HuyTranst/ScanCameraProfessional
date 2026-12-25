import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../drivers/dahua_dhip_driver.dart';
import '../drivers/hikvision_sadp_driver.dart';
import '../drivers/onvif_driver.dart';
import '../models/camera_device.dart';
import '../models/password_entry.dart';
import '../models/project_model.dart';

class AuthAttemptResult {
  final bool success;
  final PasswordEntry? matchedEntry;
  final String message;

  const AuthAttemptResult({
    required this.success,
    this.matchedEntry,
    required this.message,
  });
}

/// Service xử lý đăng nhập an toàn, đổi IP (đơn & hàng loạt), đổi port, đổi password, reboot.
/// Không brute-force: giới hạn tối đa 2 lần thử / thiết bị với độ trễ an toàn tránh khóa camera.
class CameraConfigService {
  static const int maxAutoAuthAttempts = 2;

  final AppDatabase db;
  final DahuaDhipDriver _dahua = DahuaDhipDriver();
  final HikvisionSadpDriver _hik = HikvisionSadpDriver();
  final OnvifDriver _onvif = OnvifDriver();
  final Uuid _uuid = const Uuid();

  CameraConfigService(this.db);

  /// Kiểm tra IP đã có thiết bị nào sử dụng trong LAN chưa (tránh trùng IP).
  Future<bool> isIpInUse(String ip) async {
    for (final port in [80, 554, 443, 8000, 37777]) {
      try {
        final s = await Socket.connect(ip, port, timeout: const Duration(milliseconds: 350));
        s.destroy();
        return true;
      } catch (_) {}
    }
    return false;
  }

  /// Tính IP kế tiếp khi đổi IP hàng loạt (ví dụ 192.168.1.201 -> 192.168.1.202).
  static String incrementIp(String baseIp, int offset) {
    final parts = baseIp.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((p) => p == null)) return baseIp;
    int total = (parts[0]! << 24) | (parts[1]! << 16) | (parts[2]! << 8) | parts[3]!;
    total += offset;
    return '${(total >> 24) & 0xFF}.${(total >> 16) & 0xFF}.${(total >> 8) & 0xFF}.${total & 0xFF}';
  }

  /// Thử đăng nhập với một tài khoản cụ thể.
  Future<bool> testSingleLogin(CameraDevice device, String username, String password) async {
    switch (device.brand) {
      case CameraBrand.dahua:
      case CameraBrand.imou:
      case CameraBrand.kbvision:
        final ok = await _dahua.testLogin(
          ip: device.ip,
          httpPort: device.httpPort,
          username: username,
          password: password,
        );
        if (ok) return true;
        break;
      case CameraBrand.hikvision:
      case CameraBrand.ezviz:
        final ok = await _hik.testLogin(
          ip: device.ip,
          httpPort: device.httpPort,
          username: username,
          password: password,
        );
        if (ok) return true;
        break;
      default:
        break;
    }

    // Fallback qua ONVIF GetDeviceInformation
    final onvifInfo = await _onvif.getDeviceInformation(
      ip: device.ip,
      port: device.onvifPort,
      username: username,
      password: password,
    );
    return onvifInfo != null;
  }

  /// Tự động thử tài khoản đã lưu theo thứ tự ưu tiên (tối đa [maxAutoAuthAttempts] lần).
  Future<AuthAttemptResult> authenticateFromVault(CameraDevice device) async {
    if (!device.isInitialized) {
      return const AuthAttemptResult(
        success: false,
        message: 'Camera chưa kích hoạt, cần đặt mật khẩu mới.',
      );
    }

    final candidates = await db.resolveCredentialsForDevice(device);
    if (candidates.isEmpty) {
      return const AuthAttemptResult(
        success: false,
        message: 'Chưa có tài khoản phù hợp trong Default Password Manager.',
      );
    }

    final limited = candidates.take(maxAutoAuthAttempts).toList();
    for (int i = 0; i < limited.length; i++) {
      final entry = limited[i];
      final ok = await testSingleLogin(device, entry.username, entry.password);
      if (ok) {
        await db.upsertCameras([device.copyWith(authStatus: AuthStatus.authenticated)]);
        return AuthAttemptResult(
          success: true,
          matchedEntry: entry,
          message: 'Xác thực thành công với user "${entry.username}"',
        );
      }
      if (i + 1 < limited.length) {
        await Future.delayed(const Duration(milliseconds: 800));
      }
    }

    await db.upsertCameras([device.copyWith(authStatus: AuthStatus.authFailed)]);
    return AuthAttemptResult(
      success: false,
      message: 'Thử ${limited.length} tài khoản lưu trữ thất bại (đã dừng để tránh khóa camera).',
    );
  }

  /// Đổi IP / Subnet / Gateway / DHCP và lưu lịch sử trước khi thay đổi.
  Future<(bool, String)> changeIp({
    required CameraDevice device,
    required String username,
    required String password,
    required String newIp,
    required String subnetMask,
    required String gateway,
    required bool dhcp,
    bool checkConflict = true,
  }) async {
    if (checkConflict && !dhcp && newIp != device.ip) {
      final conflict = await isIpInUse(newIp);
      if (conflict) {
        return (false, 'Phát hiện xung đột: IP $newIp đang được thiết bị khác sử dụng!');
      }
    }

    final beforeJson = jsonEncode({
      'ip': device.ip,
      'subnet': device.subnet,
      'gateway': device.gateway,
      'dhcp': device.isDhcp,
    });

    late (bool, String) res;
    switch (device.brand) {
      case CameraBrand.dahua:
      case CameraBrand.imou:
      case CameraBrand.kbvision:
        res = await _dahua.setNetworkConfig(
          ip: device.ip,
          httpPort: device.httpPort,
          username: username,
          password: password,
          newIp: newIp,
          subnetMask: subnetMask,
          gateway: gateway,
          dhcp: dhcp,
        );
        break;
      case CameraBrand.hikvision:
      case CameraBrand.ezviz:
        res = await _hik.setNetworkConfig(
          ip: device.ip,
          httpPort: device.httpPort,
          username: username,
          password: password,
          newIp: newIp,
          subnetMask: subnetMask,
          gateway: gateway,
          dhcp: dhcp,
        );
        break;
      default:
        res = (false, 'Hãng ${device.brand.displayName} chưa hỗ trợ đổi IP trực tiếp qua driver này.');
    }

    await db.recordConfigHistory(ConfigHistoryEntry(
      id: _uuid.v4(),
      deviceId: device.id,
      deviceIp: device.ip,
      action: 'CHANGE_IP',
      beforeJson: beforeJson,
      afterJson: jsonEncode({
        'ip': newIp,
        'subnet': subnetMask,
        'gateway': gateway,
        'dhcp': dhcp,
      }),
      success: res.$1,
      message: res.$2,
      timestamp: DateTime.now(),
    ));

    if (res.$1) {
      await db.recordIpChange(
        id: _uuid.v4(),
        deviceId: device.id,
        oldIp: device.ip,
        newIp: newIp,
        oldPort: device.httpPort,
        newPort: device.httpPort,
      );
      await db.upsertCameras([
        device.copyWith(
          id: CameraDevice.buildId(newIp, device.serial),
          ip: newIp,
          subnet: subnetMask,
          gateway: gateway,
          isDhcp: dhcp,
        ),
      ]);
    }

    return res;
  }

  /// Đổi mật khẩu và tự động cập nhật vào Password Manager nếu thành công.
  Future<(bool, String)> changePassword({
    required CameraDevice device,
    required String username,
    required String oldPassword,
    required String newPassword,
    bool autoSaveToVault = true,
  }) async {
    late (bool, String) res;
    switch (device.brand) {
      case CameraBrand.dahua:
      case CameraBrand.imou:
      case CameraBrand.kbvision:
        res = await _dahua.modifyPassword(
          ip: device.ip,
          httpPort: device.httpPort,
          username: username,
          oldPassword: oldPassword,
          newPassword: newPassword,
        );
        break;
      case CameraBrand.hikvision:
      case CameraBrand.ezviz:
        res = await _hik.modifyPassword(
          ip: device.ip,
          httpPort: device.httpPort,
          username: username,
          oldPassword: oldPassword,
          newPassword: newPassword,
        );
        break;
      default:
        res = (false, 'Hãng ${device.brand.displayName} chưa hỗ trợ đổi mật khẩu từ xa.');
    }

    await db.recordConfigHistory(ConfigHistoryEntry(
      id: _uuid.v4(),
      deviceId: device.id,
      deviceIp: device.ip,
      action: 'CHANGE_PASSWORD',
      beforeJson: '{"username":"$username"}',
      afterJson: '{"username":"$username","updated":${res.$1}}',
      success: res.$1,
      message: res.$2,
      timestamp: DateTime.now(),
    ));

    if (res.$1 && autoSaveToVault) {
      final now = DateTime.now();
      await db.upsertPasswordEntry(PasswordEntry(
        id: 'cam_${device.id}_$username',
        brand: device.brand.displayName,
        model: device.model,
        deviceId: device.serial.isNotEmpty ? device.serial : device.ip,
        username: username,
        password: newPassword,
        note: 'Tự động lưu sau khi đổi mật khẩu (${device.ip})',
        priority: 1,
        isEnabled: true,
        isDefault: false,
        createdAt: now,
        updatedAt: now,
      ));
    }

    return res;
  }

  Future<(bool, String)> changePorts({
    required CameraDevice device,
    required String username,
    required String password,
    int? newHttpPort,
    int? newRtspPort,
    int? newSdkPort,
  }) async {
    if (device.brand == CameraBrand.dahua ||
        device.brand == CameraBrand.imou ||
        device.brand == CameraBrand.kbvision) {
      final res = await _dahua.setPorts(
        ip: device.ip,
        currentHttpPort: device.httpPort,
        username: username,
        password: password,
        newHttpPort: newHttpPort,
        newRtspPort: newRtspPort,
        newSdkPort: newSdkPort,
      );
      await db.recordConfigHistory(ConfigHistoryEntry(
        id: _uuid.v4(),
        deviceId: device.id,
        deviceIp: device.ip,
        action: 'CHANGE_PORTS',
        beforeJson: jsonEncode({'http': device.httpPort, 'rtsp': device.rtspPort, 'sdk': device.sdkPort}),
        afterJson: jsonEncode({'http': newHttpPort ?? device.httpPort, 'rtsp': newRtspPort ?? device.rtspPort, 'sdk': newSdkPort ?? device.sdkPort}),
        success: res.$1,
        message: res.$2,
        timestamp: DateTime.now(),
      ));
      if (res.$1) {
        await db.upsertCameras([
          device.copyWith(
            httpPort: newHttpPort ?? device.httpPort,
            rtspPort: newRtspPort ?? device.rtspPort,
            sdkPort: newSdkPort ?? device.sdkPort,
          ),
        ]);
      }
      return res;
    }
    return (false, 'Đổi port hiện hỗ trợ trực tiếp cho Dahua / Imou / KBVision.');
  }

  Future<(bool, String)> rebootDevice({
    required CameraDevice device,
    required String username,
    required String password,
  }) async {
    late (bool, String) res;
    switch (device.brand) {
      case CameraBrand.dahua:
      case CameraBrand.imou:
      case CameraBrand.kbvision:
        res = await _dahua.reboot(
          ip: device.ip,
          httpPort: device.httpPort,
          username: username,
          password: password,
        );
        break;
      case CameraBrand.hikvision:
      case CameraBrand.ezviz:
        res = await _hik.reboot(
          ip: device.ip,
          httpPort: device.httpPort,
          username: username,
          password: password,
        );
        break;
      default:
        final ok = await _onvif.systemReboot(
          ip: device.ip,
          port: device.onvifPort,
          username: username,
          password: password,
        );
        res = (ok, ok ? 'Đã gửi lệnh Reboot ONVIF' : 'Không thể Reboot qua ONVIF');
    }

    await db.recordConfigHistory(ConfigHistoryEntry(
      id: _uuid.v4(),
      deviceId: device.id,
      deviceIp: device.ip,
      action: 'REBOOT',
      beforeJson: '{}',
      afterJson: '{}',
      success: res.$1,
      message: res.$2,
      timestamp: DateTime.now(),
    ));
    return res;
  }
}
