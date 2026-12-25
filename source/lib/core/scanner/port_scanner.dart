import 'dart:async';
import 'dart:io';

enum PortState { open, closed, filtered }

class PortScanResult {
  final String ip;
  final int port;
  final PortState state;
  final String serviceName;
  final int responseTimeMs;
  final String deviceCategory; // Camera / Router / Firewall / Unknown

  const PortScanResult({
    required this.ip,
    required this.port,
    required this.state,
    required this.serviceName,
    required this.responseTimeMs,
    this.deviceCategory = 'Unknown',
  });
}

/// Port Scanner chuyên dụng cho CCTV: hỗ trợ 1-65535, Custom Port, nhiều IP,
/// phân biệt Open/Closed/Filtered và phân loại Camera / Router / Firewall.
class PortScanner {
  static const Map<int, String> cctvServices = {
    21: 'FTP',
    22: 'SSH',
    23: 'Telnet',
    53: 'DNS (Router)',
    80: 'HTTP / ONVIF Web',
    443: 'HTTPS',
    554: 'RTSP Video Stream',
    1900: 'UPnP / SSDP',
    3702: 'ONVIF WS-Discovery',
    5000: 'Synology / ONVIF Alt',
    8000: 'Hikvision SDK',
    8080: 'HTTP Alt / ONVIF',
    8443: 'HTTPS Alt',
    8554: 'RTSP Alt',
    8899: 'ONVIF / Xiongmai',
    9000: 'Uniview / SDK',
    34567: 'Xiongmai / Generic DVR',
    37777: 'Dahua / KBVision NetSDK',
    37810: 'Dahua DHDiscover',
  };

  static List<int> parsePortSpec(String spec) {
    final ports = <int>{};
    for (final part in spec.split(RegExp(r'[\s,;]+'))) {
      final t = part.trim();
      if (t.isEmpty) continue;
      if (t.contains('-')) {
        final bounds = t.split('-');
        final start = int.tryParse(bounds[0].trim()) ?? 1;
        final end = int.tryParse(bounds[1].trim()) ?? start;
        for (int p = start; p <= end && p <= 65535; p++) {
          if (p >= 1) ports.add(p);
        }
      } else {
        final p = int.tryParse(t);
        if (p != null && p >= 1 && p <= 65535) ports.add(p);
      }
    }
    return ports.toList()..sort();
  }

  static String classifyHostByOpenPorts(List<int> openPorts) {
    final hasCctv = openPorts.any((p) => [554, 8000, 37777, 8899, 34567, 8554].contains(p));
    final hasRouter = openPorts.contains(53) || (openPorts.contains(80) && openPorts.contains(443) && !hasCctv);
    if (hasCctv) return 'Camera / NVR';
    if (hasRouter) return 'Router / Gateway';
    if (openPorts.isEmpty) return 'Firewall / Filtered';
    return 'Network Host';
  }

  Future<List<PortScanResult>> scanIpPorts({
    required String ip,
    required List<int> ports,
    Duration timeout = const Duration(milliseconds: 500),
    int concurrency = 64,
    void Function(double progress, PortScanResult? latestOpen)? onProgress,
  }) async {
    final results = <PortScanResult>[];
    int completed = 0;

    for (int i = 0; i < ports.length; i += concurrency) {
      final chunk = ports.skip(i).take(concurrency).toList();
      final chunkResults = await Future.wait(chunk.map((port) async {
        final sw = Stopwatch()..start();
        PortState state = PortState.filtered;
        try {
          final socket = await Socket.connect(ip, port, timeout: timeout);
          state = PortState.open;
          socket.destroy();
        } on SocketException catch (e) {
          final msg = e.message.toLowerCase();
          if (msg.contains('refused') || e.osError?.errorCode == 111 || e.osError?.errorCode == 61) {
            state = PortState.closed;
          } else {
            state = PortState.filtered;
          }
        } on TimeoutException {
          state = PortState.filtered;
        } catch (_) {
          state = PortState.filtered;
        }
        sw.stop();
        return PortScanResult(
          ip: ip,
          port: port,
          state: state,
          serviceName: cctvServices[port] ?? 'TCP/$port',
          responseTimeMs: sw.elapsedMilliseconds,
        );
      }));

      for (final r in chunkResults) {
        results.add(r);
        if (r.state == PortState.open) {
          onProgress?.call(completed / ports.length, r);
        }
      }
      completed += chunk.length;
      onProgress?.call(completed / ports.length, null);
    }

    final openPorts = results.where((r) => r.state == PortState.open).map((r) => r.port).toList();
    final category = classifyHostByOpenPorts(openPorts);
    return results
        .map((r) => PortScanResult(
              ip: r.ip,
              port: r.port,
              state: r.state,
              serviceName: r.serviceName,
              responseTimeMs: r.responseTimeMs,
              deviceCategory: category,
            ))
        .toList();
  }
}
