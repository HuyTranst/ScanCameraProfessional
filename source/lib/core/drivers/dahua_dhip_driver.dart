import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../models/camera_device.dart';
import '../network/http_digest_client.dart';
import '../network/oui_database.dart';

/// Driver chuẩn DHDiscover (UDP 37810) và HTTP CGI cho Dahua, Imou, KBVision.
class DahuaDhipDriver {
  static const int dhipPort = 37810;
  static const List<int> _dhipMagic = [0x44, 0x48, 0x49, 0x50]; // "DHIP"

  final HttpDigestClient _http = HttpDigestClient();

  /// Tạo gói tin DHIP Search 32-byte header + JSON payload.
  static Uint8List buildSearchPacket() {
    final jsonBytes = utf8.encode(
      jsonEncode({
        'method': 'DHDiscover.search',
        'params': {'mac': '', 'uni': 0},
      }),
    );
    final len = jsonBytes.length;
    final header = Uint8List(32);
    header[0] = 0x20;
    header[4] = 0x44;
    header[5] = 0x48;
    header[6] = 0x49;
    header[7] = 0x50;
    header[16] = len & 0xFF;
    header[17] = (len >> 8) & 0xFF;
    header[18] = (len >> 16) & 0xFF;
    header[19] = (len >> 24) & 0xFF;
    header[24] = header[16];
    header[25] = header[17];
    header[26] = header[18];
    header[27] = header[19];

    final packet = Uint8List(32 + len);
    packet.setRange(0, 32, header);
    packet.setRange(32, 32 + len, jsonBytes);
    return packet;
  }

  /// Giải mã gói tin phản hồi `client.notifyDevInfo`.
  static CameraDevice? parseResponse(Uint8List data, String senderIp, {int rttMs = 0}) {
    if (data.length <= 32) return null;
    for (int i = 0; i < 4; i++) {
      if (data[4 + i] != _dhipMagic[i]) return null;
    }

    final firstBrace = data.indexOf(0x7B);
    final lastBrace = data.lastIndexOf(0x7D);
    if (firstBrace < 0 || lastBrace <= firstBrace) return null;

    try {
      final jsonStr = utf8.decode(data.sublist(firstBrace, lastBrace + 1), allowMalformed: true);
      final obj = jsonDecode(jsonStr);
      if (obj is! Map<String, dynamic>) return null;
      final params = obj['params'];
      if (params is! Map<String, dynamic>) return null;
      final dev = params['deviceInfo'];
      if (dev is! Map<String, dynamic>) return null;

      final ipv4 = dev['IPv4Address'] as Map<String, dynamic>?;
      final ip = (ipv4?['IPAddress'] as String?)?.trim().isNotEmpty == true
          ? (ipv4!['IPAddress'] as String).trim()
          : senderIp;
      final subnet = (ipv4?['SubnetMask'] as String?) ?? '255.255.255.0';
      final gateway = (ipv4?['DefaultGateway'] as String?) ?? '';
      final isDhcp = (ipv4?['DhcpEnable'] as bool?) ?? true;

      final serial = (dev['SerialNo'] as String?) ?? '';
      final mac = OuiDatabase.normalizeMac(
        (dev['mac'] as String?) ?? (obj['mac'] as String?) ?? '',
      );
      final vendor = (dev['Vendor'] as String?) ?? '';
      final machineName = (dev['MachineName'] as String?) ?? '';
      final deviceType = (dev['DeviceType'] as String?) ?? '';
      final model = deviceType.isNotEmpty
          ? deviceType
          : (machineName.isNotEmpty ? machineName : 'IPC');
      final firmware = (dev['Version'] as String?) ?? '';
      final sdkPort = (dev['Port'] as int?) ?? 37777;
      final httpPort = (dev['HttpPort'] as int?) ?? 80;
      final initVal = (dev['Init'] as int?) ?? 0;
      final isInit = (initVal > 1) || ((initVal & 2) != 0);
      final deviceClass = (dev['DeviceClass'] as String?) ?? 'IPC';

      final brand = _classifyBrand(vendor, model, machineName, mac);

      return CameraDevice(
        id: CameraDevice.buildId(ip, serial),
        ip: ip,
        mac: mac,
        brand: brand,
        model: model,
        serial: serial,
        deviceId: serial,
        firmware: firmware,
        httpPort: httpPort,
        httpsPort: 443,
        rtspPort: 554,
        onvifPort: httpPort,
        sdkPort: sdkPort,
        isOnline: true,
        isDhcp: isDhcp,
        gateway: gateway,
        subnet: subnet,
        authStatus: isInit ? AuthStatus.untested : AuthStatus.uninitialized,
        responseTimeMs: rttMs,
        isInitialized: isInit,
        initBitmask: initVal,
        discoverySource: 'DHIP-37810',
        lastSeen: DateTime.now(),
        deviceClass: deviceClass,
      );
    } catch (_) {
      return null;
    }
  }

  static CameraBrand _classifyBrand(
    String vendor,
    String model,
    String machineName,
    String mac,
  ) {
    final lv = vendor.toLowerCase();
    final lm = '$model $machineName'.toLowerCase();

    if (lv.contains('kbvision') || lm.contains('kb-') || lm.startsWith('kx-')) {
      return CameraBrand.kbvision;
    }
    if (lv.contains('lechange') ||
        lv.contains('imou') ||
        lv == 'lc' ||
        lm.contains('ipc-a') ||
        lm.contains('ipc-c') ||
        lm.contains('ipc-f') ||
        lm.contains('ipc-s') ||
        lm.contains('ranger') ||
        lm.contains('cruiser') ||
        lm.contains('cue') ||
        lm.contains('bullet')) {
      return CameraBrand.imou;
    }
    if (lv.contains('dahua') || lm.startsWith('dh-') || lm.startsWith('ipc-hd')) {
      return CameraBrand.dahua;
    }
    final byOui = OuiDatabase.lookupBrand(mac);
    return byOui != CameraBrand.unknown ? byOui : CameraBrand.dahua;
  }

  /// Quét DHDiscover bằng Broadcast + Unicast 2-Round Sweep (giãn cách 2.5ms tránh rớt gói Wi-Fi).
  Future<List<CameraDevice>> discover({
    required String subnetPrefix,
    Duration totalTimeout = const Duration(milliseconds: 5500),
    void Function(CameraDevice device)? onDeviceFound,
  }) async {
    final Map<String, CameraDevice> foundByIp = {};
    final packet = buildSearchPacket();
    final sw = Stopwatch()..start();

    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0, reuseAddress: true);
      socket.broadcastEnabled = true;

      try {
        socket.joinMulticast(InternetAddress('239.255.255.251'));
      } catch (_) {}

      final sub = socket.listen((event) {
        if (event == RawSocketEvent.read) {
          final dg = socket?.receive();
          if (dg == null) return;
          final parsed = parseResponse(
            dg.data,
            dg.address.address,
            rttMs: sw.elapsedMilliseconds,
          );
          if (parsed != null) {
            foundByIp[parsed.ip] = parsed;
            onDeviceFound?.call(parsed);
          }
        }
      });

      void sendBroadcast() {
        try {
          socket?.send(packet, InternetAddress('255.255.255.255'), dhipPort);
          socket?.send(packet, InternetAddress('239.255.255.251'), dhipPort);
          if (subnetPrefix.isNotEmpty) {
            socket?.send(packet, InternetAddress('$subnetPrefix.255'), dhipPort);
          }
        } catch (_) {}
      }

      // Đợt 1: Broadcast + Unicast sweep 1..254 giãn cách 2.5ms
      sendBroadcast();
      if (subnetPrefix.isNotEmpty) {
        for (int i = 1; i <= 254; i++) {
          try {
            socket.send(packet, InternetAddress('$subnetPrefix.$i'), dhipPort);
          } catch (_) {}
          await Future.delayed(const Duration(microseconds: 2500));
        }
      }

      // Chờ 1.2s rồi quét Đợt 2 (2-Round Sweep)
      await Future.delayed(const Duration(milliseconds: 1200));
      sendBroadcast();
      if (subnetPrefix.isNotEmpty) {
        for (int i = 1; i <= 254; i++) {
          final ip = '$subnetPrefix.$i';
          if (foundByIp.containsKey(ip)) continue;
          try {
            socket.send(packet, InternetAddress(ip), dhipPort);
          } catch (_) {}
          await Future.delayed(const Duration(microseconds: 2500));
        }
      }

      final remaining = totalTimeout - sw.elapsed;
      if (remaining > Duration.zero) {
        await Future.delayed(remaining);
      }

      await sub.cancel();
    } catch (_) {
      // Bỏ qua lỗi socket trên môi trường không hỗ trợ multicast
    } finally {
      socket?.close();
    }

    return foundByIp.values.toList();
  }

  /// Kiểm tra đăng nhập HTTP CGI Dahua/Imou/KBVision.
  Future<bool> testLogin({
    required String ip,
    required int httpPort,
    required String username,
    required String password,
  }) async {
    final uri = Uri.parse('http://$ip:$httpPort/cgi-bin/magicBox.cgi?action=getSystemInfo');
    try {
      final resp = await _http.request(
        method: 'GET',
        uri: uri,
        username: username,
        password: password,
      );
      return resp.statusCode == 200 && !resp.body.toLowerCase().contains('error');
    } catch (_) {
      return false;
    }
  }

  /// Đổi IP / Subnet / Gateway / DHCP qua Dahua HTTP CGI.
  Future<(bool, String)> setNetworkConfig({
    required String ip,
    required int httpPort,
    required String username,
    required String password,
    required String newIp,
    required String subnetMask,
    required String gateway,
    required bool dhcp,
  }) async {
    final mode = dhcp ? 'DHCP' : 'Static';
    final uri = Uri.parse(
      'http://$ip:$httpPort/cgi-bin/configManager.cgi?action=setConfig'
      '&Network.eth0.IPAddress=$newIp'
      '&Network.eth0.SubnetMask=$subnetMask'
      '&Network.eth0.DefaultGateway=$gateway'
      '&Network.eth0.Mode=$mode',
    );
    try {
      final resp = await _http.request(
        method: 'GET',
        uri: uri,
        username: username,
        password: password,
      );
      if (resp.statusCode == 200 && resp.body.trim().toUpperCase().contains('OK')) {
        return (true, 'Đã cập nhật IP sang $newIp ($mode)');
      }
      return (false, 'HTTP ${resp.statusCode}: ${resp.body}');
    } catch (e) {
      return (false, 'Lỗi kết nối: $e');
    }
  }

  /// Đổi Port HTTP / RTSP / SDK qua Dahua CGI.
  Future<(bool, String)> setPorts({
    required String ip,
    required int currentHttpPort,
    required String username,
    required String password,
    int? newHttpPort,
    int? newRtspPort,
    int? newSdkPort,
  }) async {
    final params = <String>[];
    if (newHttpPort != null) params.add('Network.Http.Port=$newHttpPort');
    if (newRtspPort != null) params.add('Network.Rtsp.Port=$newRtspPort');
    if (newSdkPort != null) params.add('Network.Tcp.Port=$newSdkPort');
    if (params.isEmpty) return (false, 'Không có port nào được chọn thay đổi');

    final uri = Uri.parse(
      'http://$ip:$currentHttpPort/cgi-bin/configManager.cgi?action=setConfig&${params.join('&')}',
    );
    try {
      final resp = await _http.request(
        method: 'GET',
        uri: uri,
        username: username,
        password: password,
      );
      if (resp.statusCode == 200 && resp.body.trim().toUpperCase().contains('OK')) {
        return (true, 'Đã cập nhật port thành công');
      }
      return (false, 'HTTP ${resp.statusCode}: ${resp.body}');
    } catch (e) {
      return (false, 'Lỗi kết nối: $e');
    }
  }

  /// Đổi mật khẩu user qua Dahua CGI.
  Future<(bool, String)> modifyPassword({
    required String ip,
    required int httpPort,
    required String username,
    required String oldPassword,
    required String newPassword,
  }) async {
    final uri = Uri.parse(
      'http://$ip:$httpPort/cgi-bin/userManager.cgi?action=modifyPassword'
      '&name=${Uri.encodeQueryComponent(username)}'
      '&pwd=${Uri.encodeQueryComponent(newPassword)}'
      '&pwdOld=${Uri.encodeQueryComponent(oldPassword)}',
    );
    try {
      final resp = await _http.request(
        method: 'GET',
        uri: uri,
        username: username,
        password: oldPassword,
      );
      if (resp.statusCode == 200 && resp.body.trim().toUpperCase().contains('OK')) {
        return (true, 'Đổi mật khẩu thành công');
      }
      return (false, 'HTTP ${resp.statusCode}: ${resp.body}');
    } catch (e) {
      return (false, 'Lỗi kết nối: $e');
    }
  }

  /// Khởi động lại camera qua Dahua CGI.
  Future<(bool, String)> reboot({
    required String ip,
    required int httpPort,
    required String username,
    required String password,
  }) async {
    final uri = Uri.parse('http://$ip:$httpPort/cgi-bin/magicBox.cgi?action=reboot');
    try {
      final resp = await _http.request(
        method: 'GET',
        uri: uri,
        username: username,
        password: password,
      );
      if (resp.statusCode == 200) {
        return (true, 'Đã gửi lệnh Reboot tới $ip');
      }
      return (false, 'HTTP ${resp.statusCode}');
    } catch (e) {
      return (false, 'Lỗi kết nối: $e');
    }
  }
}
