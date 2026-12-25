import 'dart:async';
import 'dart:io';

import '../models/camera_device.dart';

class LatencySample {
  final int seq;
  final bool success;
  final int rttMs;
  final String message;

  const LatencySample({
    required this.seq,
    required this.success,
    required this.rttMs,
    required this.message,
  });
}

class SubnetCalculation {
  final String networkAddress;
  final String broadcastAddress;
  final String subnetMask;
  final String firstHost;
  final String lastHost;
  final int usableHosts;

  const SubnetCalculation({
    required this.networkAddress,
    required this.broadcastAddress,
    required this.subnetMask,
    required this.firstHost,
    required this.lastHost,
    required this.usableHosts,
  });
}

class SecurityAuditIssue {
  final CameraDevice device;
  final String severity; // HIGH, MEDIUM, LOW
  final String title;
  final String recommendation;

  const SecurityAuditIssue({
    required this.device,
    required this.severity,
    required this.title,
    required this.recommendation,
  });
}

/// Bộ công cụ mạng chuyên dụng cho kỹ thuật viên CCTV.
class NetworkToolsService {
  /// Đo độ trễ TCP/Ping thực tế và tính Packet Loss.
  Future<LatencySample> pingTcpHost(String host, {int port = 80, int seq = 1}) async {
    final sw = Stopwatch()..start();
    try {
      final s = await Socket.connect(host, port, timeout: const Duration(seconds: 2));
      sw.stop();
      s.destroy();
      return LatencySample(
        seq: seq,
        success: true,
        rttMs: sw.elapsedMilliseconds,
        message: 'Reply from $host:$port time=${sw.elapsedMilliseconds}ms',
      );
    } catch (e) {
      sw.stop();
      return LatencySample(
        seq: seq,
        success: false,
        rttMs: sw.elapsedMilliseconds,
        message: 'Timeout/Refused $host:$port',
      );
    }
  }

  /// DNS Lookup thực tế.
  Future<List<String>> dnsLookup(String domain) async {
    final list = await InternetAddress.lookup(domain.trim());
    return list.map((e) => e.address).toList();
  }

  /// Tính toán Subnet / IP Calculator chuẩn IPv4 CIDR.
  static SubnetCalculation? calculateSubnet(String ipStr, int cidr) {
    if (cidr < 0 || cidr > 32) return null;
    final parts = ipStr.trim().split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((p) => p == null || p < 0 || p > 255)) {
      return null;
    }

    final ipInt = (parts[0]! << 24) | (parts[1]! << 16) | (parts[2]! << 8) | parts[3]!;
    final maskInt = cidr == 0 ? 0 : (0xFFFFFFFF << (32 - cidr)) & 0xFFFFFFFF;
    final netInt = ipInt & maskInt;
    final bcastInt = netInt | (~maskInt & 0xFFFFFFFF);
    final usable = cidr >= 31 ? 0 : (bcastInt - netInt - 1);

    String fmt(int val) =>
        '${(val >> 24) & 0xFF}.${(val >> 16) & 0xFF}.${(val >> 8) & 0xFF}.${val & 0xFF}';

    return SubnetCalculation(
      networkAddress: fmt(netInt),
      broadcastAddress: fmt(bcastInt),
      subnetMask: fmt(maskInt),
      firstHost: cidr >= 31 ? fmt(netInt) : fmt(netInt + 1),
      lastHost: cidr >= 31 ? fmt(bcastInt) : fmt(bcastInt - 1),
      usableHosts: usable,
    );
  }

  /// Phát hiện trùng IP trong danh sách thiết bị đã quét.
  static Map<String, List<CameraDevice>> detectDuplicateIps(List<CameraDevice> devices) {
    final byIp = <String, List<CameraDevice>>{};
    for (final d in devices) {
      byIp.putIfAbsent(d.ip, () => []).add(d);
    }
    byIp.removeWhere((_, list) => list.length < 2);
    return byIp;
  }

  /// Kiểm tra bảo mật cơ bản cho hệ thống camera (Security Audit).
  static List<SecurityAuditIssue> runSecurityAudit(List<CameraDevice> devices) {
    final issues = <SecurityAuditIssue>[];
    for (final d in devices) {
      if (!d.isInitialized) {
        issues.add(SecurityAuditIssue(
          device: d,
          severity: 'HIGH',
          title: 'Camera chưa kích hoạt mật khẩu (${d.ip})',
          recommendation: 'Kích hoạt và đặt mật khẩu mạnh ngay qua SET PASS.',
        ));
      }
      if (d.httpPort == 80 && d.httpsPort == 0) {
        issues.add(SecurityAuditIssue(
          device: d,
          severity: 'MEDIUM',
          title: 'Chỉ dùng HTTP không mã hóa (${d.ip}:80)',
          recommendation: 'Bật HTTPS hoặc đổi port HTTP mặc định nếu NAT ra ngoài.',
        ));
      }
      if (d.authStatus == AuthStatus.authFailed) {
        issues.add(SecurityAuditIssue(
          device: d,
          severity: 'LOW',
          title: 'Chưa khớp tài khoản trong Password Manager (${d.ip})',
          recommendation: 'Cập nhật mật khẩu đúng vào SET PASS để quản lý đồng bộ.',
        ));
      }
    }
    return issues;
  }
}
