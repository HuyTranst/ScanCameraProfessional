import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../models/camera_device.dart';
import '../network/http_digest_client.dart';

/// Driver chuẩn ONVIF WS-Discovery (UDP 3702) và SOAP Device/Media/PTZ Services.
class OnvifDriver {
  static const int wsDiscoveryPort = 3702;
  static const String wsMulticastIp = '239.255.255.250';

  final HttpDigestClient _http = HttpDigestClient(timeout: const Duration(seconds: 5));
  final Uuid _uuid = const Uuid();

  String _buildWsDiscoveryProbe() {
    final msgId = _uuid.v4();
    return '''<?xml version="1.0" encoding="UTF-8"?>
<e:Envelope xmlns:e="http://www.w3.org/2003/05/soap-envelope"
            xmlns:w="http://schemas.xmlsoap.org/ws/2004/08/addressing"
            xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery"
            xmlns:dn="http://www.onvif.org/ver10/network/wsdl">
  <e:Header>
    <w:MessageID>uuid:$msgId</w:MessageID>
    <w:To e:mustUnderstand="true">urn:schemas-xmlsoap-org:ws:2005:04:discovery</w:To>
    <w:Action a:mustUnderstand="true" xmlns:a="http://schemas.xmlsoap.org/ws/2004/08/addressing">http://schemas.xmlsoap.org/ws/2005/04/discovery/Probe</w:Action>
  </e:Header>
  <e:Body>
    <d:Probe><d:Types>dn:NetworkVideoTransmitter</d:Types></d:Probe>
  </e:Body>
</e:Envelope>''';
  }

  Future<List<CameraDevice>> discover({
    Duration timeout = const Duration(seconds: 4),
    void Function(CameraDevice device)? onDeviceFound,
  }) async {
    final Map<String, CameraDevice> found = {};
    final probe = utf8.encode(_buildWsDiscoveryProbe());
    final sw = Stopwatch()..start();

    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0, reuseAddress: true);
      socket.broadcastEnabled = true;
      try {
        socket.joinMulticast(InternetAddress(wsMulticastIp));
      } catch (_) {}

      final sub = socket.listen((event) {
        if (event == RawSocketEvent.read) {
          final dg = socket?.receive();
          if (dg == null) return;
          final xml = utf8.decode(dg.data, allowMalformed: true);
          final dev = parseProbeMatch(xml, dg.address.address, rttMs: sw.elapsedMilliseconds);
          if (dev != null) {
            found[dev.ip] = dev;
            onDeviceFound?.call(dev);
          }
        }
      });

      for (int i = 0; i < 2; i++) {
        try {
          socket.send(probe, InternetAddress(wsMulticastIp), wsDiscoveryPort);
          socket.send(probe, InternetAddress('255.255.255.255'), wsDiscoveryPort);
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

  static CameraDevice? parseProbeMatch(String xml, String senderIp, {int rttMs = 0}) {
    if (!xml.contains('ProbeMatch') && !xml.contains('XAddrs')) return null;

    final xaddrsMatch = RegExp(r'<[^:>]*:?XAddrs>([^<]+)</[^:>]*:?XAddrs>').firstMatch(xml);
    final scopesMatch = RegExp(r'<[^:>]*:?Scopes>([^<]+)</[^:>]*:?Scopes>').firstMatch(xml);
    final addrMatch = RegExp(r'<[^:>]*:?Address>([^<]+)</[^:>]*:?Address>').firstMatch(xml);

    final xaddrs = xaddrsMatch?.group(1)?.trim() ?? '';
    final scopes = scopesMatch?.group(1)?.trim() ?? '';
    final uuidStr = addrMatch?.group(1)?.replaceAll('urn:uuid:', '').trim() ?? '';

    int onvifPort = 80;
    String ip = senderIp;
    if (xaddrs.isNotEmpty) {
      final firstUrl = xaddrs.split(RegExp(r'\s+')).first;
      final parsedUri = Uri.tryParse(firstUrl);
      if (parsedUri != null) {
        if (parsedUri.host.isNotEmpty) ip = parsedUri.host;
        if (parsedUri.hasPort) onvifPort = parsedUri.port;
      }
    }

    String model = 'ONVIF Camera';
    CameraBrand brand = CameraBrand.onvif;
    final decodedScopes = Uri.decodeFull(scopes);
    final nameMatch = RegExp(r'onvif://www\.onvif\.org/name/([^\s]+)').firstMatch(decodedScopes);
    final hwMatch = RegExp(r'onvif://www\.onvif\.org/hardware/([^\s]+)').firstMatch(decodedScopes);
    if (hwMatch != null) {
      model = hwMatch.group(1)!;
    } else if (nameMatch != null) {
      model = nameMatch.group(1)!;
    }

    final lowerAll = '$decodedScopes $model'.toLowerCase();
    if (lowerAll.contains('hikvision')) brand = CameraBrand.hikvision;
    if (lowerAll.contains('dahua')) brand = CameraBrand.dahua;
    if (lowerAll.contains('imou') || lowerAll.contains('lechange')) brand = CameraBrand.imou;
    if (lowerAll.contains('uniview') || lowerAll.contains('unv')) brand = CameraBrand.uniview;
    if (lowerAll.contains('axis')) brand = CameraBrand.axis;
    if (lowerAll.contains('reolink')) brand = CameraBrand.reolink;
    if (lowerAll.contains('vigi') || lowerAll.contains('tp-link')) brand = CameraBrand.tplinkVigi;
    if (lowerAll.contains('tiandy')) brand = CameraBrand.tiandy;
    if (lowerAll.contains('vivotek')) brand = CameraBrand.vivotek;
    if (lowerAll.contains('bosch')) brand = CameraBrand.bosch;
    if (lowerAll.contains('panasonic')) brand = CameraBrand.panasonic;
    if (lowerAll.contains('hanwha') || lowerAll.contains('wisenet')) brand = CameraBrand.hanwha;

    return CameraDevice(
      id: CameraDevice.buildId(ip, uuidStr),
      ip: ip,
      brand: brand,
      model: model,
      deviceId: uuidStr,
      httpPort: onvifPort,
      onvifPort: onvifPort,
      rtspPort: 554,
      isOnline: true,
      responseTimeMs: rttMs,
      discoverySource: 'ONVIF-3702',
      lastSeen: DateTime.now(),
    );
  }

  /// Tạo WS-UsernameToken SOAP Security Header (PasswordDigest = Base64(SHA1(Nonce + Created + Password))).
  String _buildWsSecurityHeader(String username, String password) {
    final rng = Random.secure();
    final nonceBytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final nonceB64 = base64Encode(nonceBytes);
    final created = DateTime.now().toUtc().toIso8601String();
    final digestInput = <int>[
      ...nonceBytes,
      ...utf8.encode(created),
      ...utf8.encode(password),
    ];
    final passwordDigest = base64Encode(sha1.convert(digestInput).bytes);

    return '''
  <s:Header>
    <Security s:mustUnderstand="1" xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-secext-1.0.xsd">
      <UsernameToken>
        <Username>$username</Username>
        <Password Type="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-username-token-profile-1.0#PasswordDigest">$passwordDigest</Password>
        <Nonce EncodingType="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-soap-message-security-1.0#Base64Binary">$nonceB64</Nonce>
        <Created xmlns="http://docs.oasis-open.org/wss/2004/01/oasis-200401-wss-wssecurity-utility-1.0.xsd">$created</Created>
      </UsernameToken>
    </Security>
  </s:Header>''';
  }

  Future<String?> _sendSoap({
    required String url,
    required String bodyXml,
    String? username,
    String? password,
  }) async {
    final secHeader = (username != null && username.isNotEmpty && password != null)
        ? _buildWsSecurityHeader(username, password)
        : '';
    final envelope = '''<?xml version="1.0" encoding="UTF-8"?>
<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope">
  $secHeader
  <s:Body>$bodyXml</s:Body>
</s:Envelope>''';

    try {
      final resp = await _http.request(
        method: 'POST',
        uri: Uri.parse(url),
        username: username,
        password: password,
        headers: {'Content-Type': 'application/soap+xml; charset=utf-8'},
        body: envelope,
      );
      if (resp.statusCode == 200) return resp.body;
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, String>?> getDeviceInformation({
    required String ip,
    required int port,
    required String username,
    required String password,
  }) async {
    final resp = await _sendSoap(
      url: 'http://$ip:$port/onvif/device_service',
      bodyXml: '<GetDeviceInformation xmlns="http://www.onvif.org/ver10/device/wsdl"/>',
      username: username,
      password: password,
    );
    if (resp == null) return null;

    String extract(String tag) {
      final m = RegExp('<[^:>]*:?$tag>([^<]*)</[^:>]*:?$tag>').firstMatch(resp);
      return m?.group(1)?.trim() ?? '';
    }

    return {
      'manufacturer': extract('Manufacturer'),
      'model': extract('Model'),
      'firmware': extract('FirmwareVersion'),
      'serial': extract('SerialNumber'),
      'hardwareId': extract('HardwareId'),
    };
  }

  Future<List<String>> getProfiles({
    required String ip,
    required int port,
    required String username,
    required String password,
  }) async {
    final resp = await _sendSoap(
      url: 'http://$ip:$port/onvif/media_service',
      bodyXml: '<GetProfiles xmlns="http://www.onvif.org/ver10/media/wsdl"/>',
      username: username,
      password: password,
    );
    if (resp == null) return [];
    final matches = RegExp(r'token="([^"]+)"').allMatches(resp);
    return matches.map((m) => m.group(1)!).toSet().toList();
  }

  Future<String?> getStreamUri({
    required String ip,
    required int port,
    required String username,
    required String password,
    required String profileToken,
  }) async {
    final body = '''
<GetStreamUri xmlns="http://www.onvif.org/ver10/media/wsdl">
  <StreamSetup>
    <Stream xmlns="http://www.onvif.org/ver10/schema">RTP-Unicast</Stream>
    <Transport xmlns="http://www.onvif.org/ver10/schema"><Protocol>RTSP</Protocol></Transport>
  </StreamSetup>
  <ProfileToken>$profileToken</ProfileToken>
</GetStreamUri>''';

    final resp = await _sendSoap(
      url: 'http://$ip:$port/onvif/media_service',
      bodyXml: body,
      username: username,
      password: password,
    );
    if (resp == null) return null;
    final m = RegExp(r'<[^:>]*:?Uri>([^<]+)</[^:>]*:?Uri>').firstMatch(resp);
    return m?.group(1)?.trim();
  }

  Future<bool> systemReboot({
    required String ip,
    required int port,
    required String username,
    required String password,
  }) async {
    final resp = await _sendSoap(
      url: 'http://$ip:$port/onvif/device_service',
      bodyXml: '<SystemReboot xmlns="http://www.onvif.org/ver10/device/wsdl"/>',
      username: username,
      password: password,
    );
    return resp != null;
  }

  Future<bool> setSystemDateTimeNow({
    required String ip,
    required int port,
    required String username,
    required String password,
  }) async {
    final now = DateTime.now().toUtc();
    final body = '''
<SetSystemDateAndTime xmlns="http://www.onvif.org/ver10/device/wsdl">
  <DateTimeType>Manual</DateTimeType>
  <DaylightSavings>false</DaylightSavings>
  <UTCDateTime>
    <Time xmlns="http://www.onvif.org/ver10/schema">
      <Hour>${now.hour}</Hour><Minute>${now.minute}</Minute><Second>${now.second}</Second>
    </Time>
    <Date xmlns="http://www.onvif.org/ver10/schema">
      <Year>${now.year}</Year><Month>${now.month}</Month><Day>${now.day}</Day>
    </Date>
  </UTCDateTime>
</SetSystemDateAndTime>''';

    final resp = await _sendSoap(
      url: 'http://$ip:$port/onvif/device_service',
      bodyXml: body,
      username: username,
      password: password,
    );
    return resp != null;
  }

  Future<bool> ptzMove({
    required String ip,
    required int port,
    required String username,
    required String password,
    required String profileToken,
    required double x,
    required double y,
    required double zoom,
  }) async {
    final body = '''
<ContinuousMove xmlns="http://www.onvif.org/ver20/ptz/wsdl">
  <ProfileToken>$profileToken</ProfileToken>
  <Velocity>
    <PanTilt x="$x" y="$y" xmlns="http://www.onvif.org/ver10/schema"/>
    <Zoom x="$zoom" xmlns="http://www.onvif.org/ver10/schema"/>
  </Velocity>
</ContinuousMove>''';
    final resp = await _sendSoap(
      url: 'http://$ip:$port/onvif/ptz_service',
      bodyXml: body,
      username: username,
      password: password,
    );
    return resp != null;
  }

  Future<bool> ptzStop({
    required String ip,
    required int port,
    required String username,
    required String password,
    required String profileToken,
  }) async {
    final body = '''
<Stop xmlns="http://www.onvif.org/ver20/ptz/wsdl">
  <ProfileToken>$profileToken</ProfileToken>
  <PanTilt>true</PanTilt>
  <Zoom>true</Zoom>
</Stop>''';
    final resp = await _sendSoap(
      url: 'http://$ip:$port/onvif/ptz_service',
      bodyXml: body,
      username: username,
      password: password,
    );
    return resp != null;
  }
}
