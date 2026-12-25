import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:network_info_plus/network_info_plus.dart';

import '../drivers/dahua_dhip_driver.dart';
import '../drivers/hikvision_sadp_driver.dart';
import '../drivers/onvif_driver.dart';
import '../models/camera_device.dart';

enum ScanMode {
  scanAllBrands('Scan All Brands'),
  scanByBrand('Scan theo hãng'),
  scanAllLiveIp('Scan All Live IP'),
  scanCustomRange('Scan IP tùy chỉnh'),
  scanMultiSubnet('Scan nhiều Subnet'),
  importList('Import TXT / CSV');

  final String label;
  const ScanMode(this.label);
}

class ScanProgress {
  final String phase;
  final double progress; // 0.0 -> 1.0
  final int foundCount;

  const ScanProgress({
    required this.phase,
    required this.progress,
    required this.foundCount,
  });
}

/// Engine quét mạng LAN đa giao thức:
/// DHIP (UDP 37810), SADP (UDP 37020), ONVIF WS-Discovery (UDP 3702),
/// SSDP (UDP 1900), TCP Connect + HTTP Banner + MAC/OUI.
class ScanEngine {
  final DahuaDhipDriver _dahua = DahuaDhipDriver();
  final HikvisionSadpDriver _hik = HikvisionSadpDriver();
  final OnvifDriver _onvif = OnvifDriver();

  bool _cancelled = false;

  void cancel() {
    _cancelled = true;
  }

  /// Lấy thông tin mạng Wi-Fi cục bộ (ưu tiên giao diện LAN, tránh 4G/5G pdp_ip0).
  Future<({String localIp, String subnetPrefix, String gateway, String subnetMask})>
      detectLocalNetwork() async {
    String? ip;
    String? gateway;
    String? mask;
    try {
      final info = NetworkInfo();
      ip = await info.getWifiIP();
      gateway = await info.getWifiGatewayIP();
      mask = await info.getWifiSubmask();
    } catch (_) {}

    if (ip == null || ip.isEmpty || ip.startsWith('10.')) {
      try {
        final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
        for (final iface in interfaces) {
          final name = iface.name.toLowerCase();
          if (name.contains('pdp') || name.contains('rmnet') || name.contains('tun')) {
            continue;
          }
          for (final addr in iface.addresses) {
            if (!addr.isLoopback &&
                (addr.address.startsWith('192.168.') || addr.address.startsWith('172.'))) {
              ip = addr.address;
              break;
            }
          }
          if (ip != null) break;
        }
      } catch (_) {}
    }

    final cleanIp = (ip != null && ip.isNotEmpty) ? ip : '192.168.1.100';
    final parts = cleanIp.split('.');
    final prefix = parts.length == 4 ? '${parts[0]}.${parts[1]}.${parts[2]}' : '192.168.1';
    return (
      localIp: cleanIp,
      subnetPrefix: prefix,
      gateway: (gateway != null && gateway.isNotEmpty) ? gateway : '$prefix.1',
      subnetMask: (mask != null && mask.isNotEmpty) ? mask : '255.255.255.0',
    );
  }

  /// Mở rộng danh sách IP từ các dạng: `192.168.1.0/24`, `192.168.1.10-192.168.1.50`, `192.168.1.10-50`, hoặc từng IP.
  static List<String> parseIpTargets(String input) {
    final ips = <String>{};
    final tokens = input.split(RegExp(r'[\s,;]+')).where((t) => t.trim().isNotEmpty);
    for (final raw in tokens) {
      final token = raw.trim();
      if (token.contains('/24')) {
        final base = token.split('/').first.split('.');
        if (base.length == 4) {
          final prefix = '${base[0]}.${base[1]}.${base[2]}';
          for (int i = 1; i <= 254; i++) {
            ips.add('$prefix.$i');
          }
        }
      } else if (token.contains('-')) {
        final parts = token.split('-');
        if (parts.length == 2) {
          final startParts = parts[0].trim().split('.');
          if (startParts.length == 4) {
            final prefix = '${startParts[0]}.${startParts[1]}.${startParts[2]}';
            final startHost = int.tryParse(startParts[3]) ?? 1;
            int endHost;
            if (parts[1].contains('.')) {
              endHost = int.tryParse(parts[1].trim().split('.').last) ?? startHost;
            } else {
              endHost = int.tryParse(parts[1].trim()) ?? startHost;
            }
            for (int i = startHost; i <= endHost && i <= 254; i++) {
              if (i >= 1) ips.add('$prefix.$i');
            }
          }
        }
      } else if (RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(token)) {
        ips.add(token);
      }
    }
    return ips.toList();
  }

  /// Thực thi quét tổng hợp theo chế độ.
  Future<List<CameraDevice>> runScan({
    required ScanMode mode,
    CameraBrand? targetBrand,
    List<String> customTargets = const [],
    List<String> multiSubnets = const [],
    required void Function(ScanProgress progress) onProgress,
    required void Function(CameraDevice device) onDeviceFound,
  }) async {
    _cancelled = false;
    final Map<String, CameraDevice> merged = {};
    final localNet = await detectLocalNetwork();

    void mergeDevice(CameraDevice dev) {
      final existing = merged[dev.ip];
      if (existing == null) {
        merged[dev.ip] = dev;
      } else {
        // Hợp nhất thông tin giàu hơn (ưu tiên protocol chuyên hãng hơn TCP/SSDP)
        merged[dev.ip] = existing.copyWith(
          mac: existing.mac.isNotEmpty ? existing.mac : dev.mac,
          brand: existing.brand != CameraBrand.unknown && existing.brand != CameraBrand.onvif
              ? existing.brand
              : dev.brand,
          model: existing.model.isNotEmpty && existing.model != 'Live Device'
              ? existing.model
              : dev.model,
          serial: existing.serial.isNotEmpty ? existing.serial : dev.serial,
          firmware: existing.firmware.isNotEmpty ? existing.firmware : dev.firmware,
          httpPort: existing.httpPort != 80 ? existing.httpPort : dev.httpPort,
          sdkPort: existing.sdkPort != 0 ? existing.sdkPort : dev.sdkPort,
          rtspPort: dev.rtspPort != 554 ? dev.rtspPort : existing.rtspPort,
          discoverySource: '${existing.discoverySource}, ${dev.discoverySource}',
        );
      }
      if (targetBrand == null ||
          mode != ScanMode.scanByBrand ||
          merged[dev.ip]!.brand == targetBrand) {
        onDeviceFound(merged[dev.ip]!);
      }
    }

    if (mode == ScanMode.scanAllBrands || mode == ScanMode.scanByBrand) {
      onProgress(ScanProgress(phase: 'Quét DHIP (37810) / SADP (37020) / ONVIF (3702)...', progress: 0.15, foundCount: merged.length));

      await Future.wait([
        _dahua.discover(subnetPrefix: localNet.subnetPrefix, onDeviceFound: mergeDevice),
        _hik.discover(onDeviceFound: mergeDevice),
        _onvif.discover(onDeviceFound: mergeDevice),
        _ssdpDiscover(onDeviceFound: mergeDevice),
      ]);
    }

    if (_cancelled) return merged.values.toList();

    // Xác định danh sách IP cần quét TCP/HTTP/RTSP
    List<String> tcpTargets = [];
    if (mode == ScanMode.scanCustomRange || mode == ScanMode.importList) {
      tcpTargets = customTargets;
    } else if (mode == ScanMode.scanMultiSubnet) {
      for (final sub in multiSubnets) {
        tcpTargets.addAll(parseIpTargets(sub));
      }
    } else if (mode == ScanMode.scanAllLiveIp || mode == ScanMode.scanAllBrands) {
      for (int i = 1; i <= 254; i++) {
        tcpTargets.add('${localNet.subnetPrefix}.$i');
      }
    }

    if (tcpTargets.isNotEmpty) {
      onProgress(ScanProgress(
        phase: 'Quét TCP Connect & HTTP/RTSP Banner (${tcpTargets.length} IP)...',
        progress: 0.55,
        foundCount: merged.length,
      ));

      const batchSize = 32;
      for (int i = 0; i < tcpTargets.length; i += batchSize) {
        if (_cancelled) break;
        final chunk = tcpTargets.skip(i).take(batchSize).toList();
        await Future.wait(chunk.map((ip) async {
          final probed = await _probeSingleHost(ip, onlyCameraPorts: mode != ScanMode.scanAllLiveIp);
          if (probed != null) mergeDevice(probed);
        }));
        final ratio = 0.55 + 0.42 * ((i + chunk.length) / tcpTargets.length);
        onProgress(ScanProgress(
          phase: 'Đang kiểm tra ${i + chunk.length}/${tcpTargets.length} IP...',
          progress: ratio.clamp(0.0, 0.99),
          foundCount: merged.length,
        ));
      }
    }

    onProgress(ScanProgress(phase: 'Hoàn tất quét', progress: 1.0, foundCount: merged.length));

    final all = merged.values.toList();
    if (mode == ScanMode.scanByBrand && targetBrand != null) {
      return all.where((d) => d.brand == targetBrand).toList();
    }
    return all;
  }

  Future<void> _ssdpDiscover({required void Function(CameraDevice) onDeviceFound}) async {
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0, reuseAddress: true);
      final req = utf8.encode(
        'M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\nMAN: "ssdp:discover"\r\nMX: 2\r\nST: ssdp:all\r\n\r\n',
      );
      final sub = socket.listen((event) {
        if (event == RawSocketEvent.read) {
          final dg = socket?.receive();
          if (dg == null) return;
          final text = utf8.decode(dg.data, allowMalformed: true);
          final lower = text.toLowerCase();
          if (lower.contains('camera') ||
              lower.contains('hikvision') ||
              lower.contains('dahua') ||
              lower.contains('axis') ||
              lower.contains('onvif') ||
              lower.contains('ipc')) {
            final brand = CameraBrand.fromString(text);
            onDeviceFound(CameraDevice(
              id: CameraDevice.buildId(dg.address.address, ''),
              ip: dg.address.address,
              brand: brand == CameraBrand.unknown ? CameraBrand.onvif : brand,
              model: 'UPnP/SSDP Device',
              discoverySource: 'SSDP-1900',
              lastSeen: DateTime.now(),
            ));
          }
        }
      });
      socket.send(req, InternetAddress('239.255.255.250'), 1900);
      await Future.delayed(const Duration(seconds: 2));
      await sub.cancel();
    } catch (_) {
    } finally {
      socket?.close();
    }
  }

  Future<CameraDevice?> _probeSingleHost(String ip, {bool onlyCameraPorts = true}) async {
    final portsToTest = onlyCameraPorts
        ? const [80, 554, 8000, 37777, 443, 8080, 8899]
        : const [80, 443, 554, 22, 23, 8000, 37777, 8080];

    final sw = Stopwatch()..start();
    final openPorts = <int>[];
    await Future.wait(portsToTest.map((port) async {
      try {
        final s = await Socket.connect(ip, port, timeout: const Duration(milliseconds: 450));
        openPorts.add(port);
        s.destroy();
      } catch (_) {}
    }));

    if (openPorts.isEmpty) return null;
    final rtt = sw.elapsedMilliseconds;

    CameraBrand brand = CameraBrand.unknown;
    if (openPorts.contains(37777)) brand = CameraBrand.dahua;
    if (openPorts.contains(8000)) brand = CameraBrand.hikvision;
    if (openPorts.contains(8899)) brand = CameraBrand.onvif;

    // Đọc HTTP Server header nhanh nếu mở port 80 hoặc 8080
    final httpPort = openPorts.contains(80)
        ? 80
        : (openPorts.contains(8080) ? 8080 : (openPorts.contains(443) ? 443 : 80));

    if (openPorts.contains(80) || openPorts.contains(8080)) {
      try {
        final client = HttpClient()..connectionTimeout = const Duration(milliseconds: 700);
        final req = await client.get(ip, httpPort, '/');
        final resp = await req.close().timeout(const Duration(milliseconds: 700));
        final serverHeader = (resp.headers.value('server') ?? '').toLowerCase();
        final authHeader = (resp.headers.value('www-authenticate') ?? '').toLowerCase();
        final combined = '$serverHeader $authHeader';
        if (combined.contains('hikvision') || combined.contains('app-webs')) {
          brand = CameraBrand.hikvision;
        } else if (combined.contains('dahua')) {
          brand = CameraBrand.dahua;
        } else if (combined.contains('axis')) {
          brand = CameraBrand.axis;
        } else if (combined.contains('reolink')) {
          brand = CameraBrand.reolink;
        } else if (combined.contains('vivotek')) {
          brand = CameraBrand.vivotek;
        } else if (combined.contains('hanwha') || combined.contains('wisenet')) {
          brand = CameraBrand.hanwha;
        }
        client.close(force: true);
      } catch (_) {}
    }

    if (onlyCameraPorts &&
        brand == CameraBrand.unknown &&
        !openPorts.contains(554) &&
        !openPorts.contains(37777) &&
        !openPorts.contains(8000)) {
      return null;
    }

    return CameraDevice(
      id: CameraDevice.buildId(ip, ''),
      ip: ip,
      brand: brand,
      model: brand == CameraBrand.unknown ? 'Live Device' : '${brand.displayName} IPC',
      httpPort: httpPort,
      httpsPort: openPorts.contains(443) ? 443 : 443,
      rtspPort: openPorts.contains(554) ? 554 : 554,
      sdkPort: openPorts.contains(37777)
          ? 37777
          : (openPorts.contains(8000) ? 8000 : 0),
      isOnline: true,
      responseTimeMs: rtt,
      discoverySource: 'TCP-${openPorts.join("/")}',
      lastSeen: DateTime.now(),
    );
  }
}
