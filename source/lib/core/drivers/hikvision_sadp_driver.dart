import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import '../models/camera_device.dart';
import '../network/http_digest_client.dart';
import '../network/oui_database.dart';

/// Driver chuẩn SADP (UDP 37020) và ISAPI (HTTP/HTTPS) cho Hikvision và Ezviz.
class HikvisionSadpDriver {
  static const int sadpPort = 37020;
  static const String sadpMulticast = '239.255.255.250';

  final HttpDigestClient _http = HttpDigestClient();
  final Uuid _uuid = const Uuid();

  String _buildSadpProbe() {
    final id = _uuid.v4().toUpperCase();
    return '<?xml version="1.0" encoding="utf-8"?>'
        '<Probe><Uuid>$id</Uuid><Types>inquiry</Types></Probe>';
  }

  Future<List<CameraDevice>> discover({
    Duration timeout = const Duration(seconds: 4),
    void Function(CameraDevice device)? onDeviceFound,
  }) async {
    final Map<String, CameraDevice> found = {};
    final probeBytes = utf8.encode(_buildSadpProbe());
    final sw = Stopwatch()..start();

    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0, reuseAddress: true);
      socket.broadcastEnabled = true;
      try {
        socket.joinMulticast(InternetAddress(sadpMulticast));
      } catch (_) {}

      final sub = socket.listen((event) {
        if (event == RawSocketEvent.read) {
          final dg = socket?.receive();
          if (dg == null) return;
          final dev = parseSadpXml(
            utf8.decode(dg.data, allowMalformed: true),
            dg.address.address,
            rttMs: sw.elapsedMilliseconds,
          );
          if (dev != null) {
            found[dev.ip] = dev;
            onDeviceFound?.call(dev);
          }
        }
      });

      for (int round = 0; round < 2; round++) {
        try {
          socket.send(probeBytes, InternetAddress(sadpMulticast), sadpPort);
          socket.send(probeBytes, InternetAddress('255.255.255.255'), sadpPort);
        } catch (_) {}
        await Future.delayed(const Duration(milliseconds: 1200));
      }

      final rem = timeout - sw.elapsed;
      if (rem > Duration.zero) await Future.delayed(rem);
      await sub.cancel();
    } catch (_) {
      // Ignore socket errors
    } finally {
      socket?.close();
    }

    return found.values.toList();
  }

  static CameraDevice? parseSadpXml(String xml, String senderIp, {int rttMs = 0}) {
    if (!xml.contains('<ProbeMatch') && !xml.contains('<DeviceSN')) return null;

    String tag(String name) {
      final m = RegExp('<$name>([^<]*)</$name>', caseSensitive: false).firstMatch(xml);
      return m?.group(1)?.trim() ?? '';
    }

    final ip = tag('IPv4Address').isNotEmpty ? tag('IPv4Address') : senderIp;
    final mac = OuiDatabase.normalizeMac(tag('MAC'));
    final model = tag('DeviceDescription').isNotEmpty
        ? tag('DeviceDescription')
        : tag('DeviceType');
    final serial = tag('DeviceSN');
    final firmware = tag('SoftwareVersion');
    final httpPort = int.tryParse(tag('HttpPort')) ?? 80;
    final sdkPort = int.tryParse(tag('CommandPort')) ?? 8000;
    final subnet = tag('IPv4SubnetMask').isNotEmpty ? tag('IPv4SubnetMask') : '255.255.255.0';
    final gateway = tag('IPv4Gateway');
    final dhcp = tag('DHCP').toLowerCase() == 'true';
    final activated = tag('Activated').toLowerCase() != 'false';

    final isEzviz = model.toUpperCase().contains('CS-') ||
        OuiDatabase.lookupBrand(mac) == CameraBrand.ezviz;

    return CameraDevice(
      id: CameraDevice.buildId(ip, serial),
      ip: ip,
      mac: mac,
      brand: isEzviz ? CameraBrand.ezviz : CameraBrand.hikvision,
      model: model.isEmpty ? 'Hikvision IPC' : model,
      serial: serial,
      deviceId: serial,
      firmware: firmware,
      httpPort: httpPort,
      httpsPort: 443,
      rtspPort: 554,
      onvifPort: httpPort,
      sdkPort: sdkPort,
      isOnline: true,
      isDhcp: dhcp,
      gateway: gateway,
      subnet: subnet,
      authStatus: activated ? AuthStatus.untested : AuthStatus.uninitialized,
      responseTimeMs: rttMs,
      isInitialized: activated,
      discoverySource: 'SADP-37020',
      lastSeen: DateTime.now(),
    );
  }

  Future<bool> testLogin({
    required String ip,
    required int httpPort,
    required String username,
    required String password,
  }) async {
    final uri = Uri.parse('http://$ip:$httpPort/ISAPI/System/deviceInfo');
    try {
      final resp = await _http.request(
        method: 'GET',
        uri: uri,
        username: username,
        password: password,
      );
      return resp.statusCode == 200 && resp.body.contains('DeviceInfo');
    } catch (_) {
      return false;
    }
  }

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
    final addressingType = dhcp ? 'dynamic' : 'static';
    final xmlBody = '''<?xml version="1.0" encoding="UTF-8"?>
<IPAddress version="2.0" xmlns="http://www.hikvision.com/ver20/XMLSchema">
  <ipVersion>v4</ipVersion>
  <addressingType>$addressingType</addressingType>
  <ipAddress>$newIp</ipAddress>
  <subnetMask>$subnetMask</subnetMask>
  <DefaultGateway><ipAddress>$gateway</ipAddress></DefaultGateway>
</IPAddress>''';

    final uri = Uri.parse('http://$ip:$httpPort/ISAPI/System/Network/interfaces/1/ipAddress');
    try {
      final resp = await _http.request(
        method: 'PUT',
        uri: uri,
        username: username,
        password: password,
        headers: {'Content-Type': 'application/xml'},
        body: xmlBody,
      );
      if (resp.statusCode == 200) {
        return (true, 'Đã cập nhật IP ISAPI sang $newIp ($addressingType)');
      }
      return (false, 'ISAPI HTTP ${resp.statusCode}: ${resp.body}');
    } catch (e) {
      return (false, 'Lỗi kết nối ISAPI: $e');
    }
  }

  Future<(bool, String)> modifyPassword({
    required String ip,
    required int httpPort,
    required String username,
    required String oldPassword,
    required String newPassword,
    String userId = '1',
  }) async {
    final xmlBody = '''<?xml version="1.0" encoding="UTF-8"?>
<User version="2.0" xmlns="http://www.hikvision.com/ver20/XMLSchema">
  <id>$userId</id>
  <userName>$username</userName>
  <password>$newPassword</password>
</User>''';

    final uri = Uri.parse('http://$ip:$httpPort/ISAPI/Security/users/$userId');
    try {
      final resp = await _http.request(
        method: 'PUT',
        uri: uri,
        username: username,
        password: oldPassword,
        headers: {'Content-Type': 'application/xml'},
        body: xmlBody,
      );
      if (resp.statusCode == 200) {
        return (true, 'Đổi mật khẩu Hikvision thành công');
      }
      return (false, 'ISAPI HTTP ${resp.statusCode}');
    } catch (e) {
      return (false, 'Lỗi kết nối ISAPI: $e');
    }
  }

  Future<(bool, String)> reboot({
    required String ip,
    required int httpPort,
    required String username,
    required String password,
  }) async {
    final uri = Uri.parse('http://$ip:$httpPort/ISAPI/System/reboot');
    try {
      final resp = await _http.request(
        method: 'PUT',
        uri: uri,
        username: username,
        password: password,
      );
      if (resp.statusCode == 200) {
        return (true, 'Đã gửi lệnh Reboot ISAPI tới $ip');
      }
      return (false, 'ISAPI HTTP ${resp.statusCode}');
    } catch (e) {
      return (false, 'Lỗi kết nối ISAPI: $e');
    }
  }
}
