import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:scan_camera_pro/core/drivers/dahua_dhip_driver.dart';
import 'package:scan_camera_pro/core/drivers/hikvision_sadp_driver.dart';
import 'package:scan_camera_pro/core/drivers/onvif_driver.dart';
import 'package:scan_camera_pro/core/drivers/rtsp_driver.dart';
import 'package:scan_camera_pro/core/models/camera_device.dart';
import 'package:scan_camera_pro/core/models/scan_history.dart';
import 'package:scan_camera_pro/core/network/oui_database.dart';
import 'package:scan_camera_pro/core/scanner/port_scanner.dart';
import 'package:scan_camera_pro/core/scanner/scan_engine.dart';
import 'package:scan_camera_pro/core/security/crypto_vault.dart';
import 'package:scan_camera_pro/core/services/camera_config_service.dart';
import 'package:scan_camera_pro/core/services/network_tools_service.dart';
import 'package:scan_camera_pro/core/services/scan_compare_service.dart';

void main() {
  group('Dahua DHIP Protocol Tests', () {
    test('buildSearchPacket creates valid 32-byte DHIP header + JSON', () {
      final pkt = DahuaDhipDriver.buildSearchPacket();
      expect(pkt.length, greaterThan(32));
      expect(pkt[0], 0x20);
      expect(String.fromCharCodes(pkt.sublist(4, 8)), 'DHIP');
    });

    test('parseResponse decodes Init bitmask and classifies Imou vs Dahua', () {
      final jsonStr = jsonEncode({
        'method': 'client.notifyDevInfo',
        'params': {
          'deviceInfo': {
            'Vendor': 'Lechange',
            'mac': 'a8:31:62:d7:b2:7a',
            'DeviceClass': 'IPC',
            'DeviceType': 'IPC-A22EP',
            'SerialNo': '91744AHPCG230E6',
            'Version': '2.810.0000000.1.R',
            'Port': 37777,
            'HttpPort': 80,
            'Init': 1158,
            'IPv4Address': {
              'IPAddress': '192.168.1.80',
              'SubnetMask': '255.255.255.0',
              'DefaultGateway': '192.168.1.1',
              'DhcpEnable': true,
            },
          },
        },
      });
      final payload = utf8.encode(jsonStr);
      final packet = Uint8List(32 + payload.length);
      packet[0] = 0x20;
      packet.setRange(4, 8, [0x44, 0x48, 0x49, 0x50]);
      packet.setRange(32, packet.length, payload);

      final dev = DahuaDhipDriver.parseResponse(packet, '192.168.1.80');
      expect(dev, isNotNull);
      expect(dev!.brand, CameraBrand.imou);
      expect(dev.isInitialized, isTrue);
      expect(dev.ip, '192.168.1.80');
      expect(dev.serial, '91744AHPCG230E6');
      expect(dev.id, '192.168.1.80_91744AHPCG230E6');
    });
  });

  group('Hikvision SADP & ONVIF & RTSP Tests', () {
    test('parseSadpXml extracts Hikvision camera fields', () {
      const xml = '''
        <ProbeMatch>
          <DeviceType>DS-2CD1023G0E-I</DeviceType>
          <DeviceSN>DS-2CD1023G0E-I20210101AAWR12345678</DeviceSN>
          <IPv4Address>192.168.1.64</IPv4Address>
          <IPv4SubnetMask>255.255.255.0</IPv4SubnetMask>
          <IPv4Gateway>192.168.1.1</IPv4Gateway>
          <MAC>c0-56-e3-11-22-33</MAC>
          <HttpPort>80</HttpPort>
          <CommandPort>8000</CommandPort>
          <Activated>true</Activated>
          <DHCP>false</DHCP>
        </ProbeMatch>
      ''';
      final dev = HikvisionSadpDriver.parseSadpXml(xml, '192.168.1.64');
      expect(dev, isNotNull);
      expect(dev!.brand, CameraBrand.hikvision);
      expect(dev.sdkPort, 8000);
      expect(dev.isDhcp, isFalse);
      expect(dev.mac, 'C0:56:E3:11:22:33');
    });

    test('parseProbeMatch parses ONVIF XAddrs and brand', () {
      const xml = '''
        <ProbeMatch>
          <EndpointReference><Address>urn:uuid:1234-5678</Address></EndpointReference>
          <Scopes>onvif://www.onvif.org/hardware/IPC-HDW2431T onvif://www.onvif.org/name/Dahua</Scopes>
          <XAddrs>http://192.168.1.108:80/onvif/device_service</XAddrs>
        </ProbeMatch>
      ''';
      final dev = OnvifDriver.parseProbeMatch(xml, '192.168.1.108');
      expect(dev, isNotNull);
      expect(dev!.brand, CameraBrand.dahua);
      expect(dev.ip, '192.168.1.108');
    });

    test('RtspDriver generates correct URLs for Dahua and Hikvision', () {
      final dahuaUrl = RtspDriver.generateRtspUrl(
        brand: CameraBrand.dahua,
        ip: '192.168.1.108',
        username: 'admin',
        password: '123',
        mainStream: true,
      );
      expect(dahuaUrl, 'rtsp://admin:123@192.168.1.108:554/cam/realmonitor?channel=1&subtype=0');

      final hikUrl = RtspDriver.generateRtspUrl(
        brand: CameraBrand.hikvision,
        ip: '192.168.1.64',
        username: 'admin',
        password: '123',
        mainStream: false,
      );
      expect(hikUrl, 'rtsp://admin:123@192.168.1.64:554/Streaming/Channels/102');
    });
  });

  group('IP Manager, Port Scanner, Compare Scan & Tools Tests', () {
    test('incrementIp & parseIpTargets work accurately', () {
      expect(CameraConfigService.incrementIp('192.168.1.201', 1), '192.168.1.202');
      expect(ScanEngine.parseIpTargets('192.168.1.10-12'), ['192.168.1.10', '192.168.1.11', '192.168.1.12']);
      expect(PortScanner.parsePortSpec('80, 554, 8000-8002'), [80, 554, 8000, 8001, 8002]);
    });

    test('ScanCompareService detects added, removed, and IP changes by serial', () {
      final now = DateTime.now();
      final base = ScanSession(
        id: '1',
        name: 'Before',
        mode: 'Scan All',
        subnet: '192.168.1.0/24',
        startedAt: now,
        finishedAt: now,
        deviceCount: 2,
        devices: [
          CameraDevice(id: '192.168.1.101_SN1', ip: '192.168.1.101', serial: 'SN1', lastSeen: now),
          CameraDevice(id: '192.168.1.102_SN2', ip: '192.168.1.102', serial: 'SN2', lastSeen: now),
        ],
      );
      final target = ScanSession(
        id: '2',
        name: 'After',
        mode: 'Scan All',
        subnet: '192.168.1.0/24',
        startedAt: now,
        finishedAt: now,
        deviceCount: 2,
        devices: [
          CameraDevice(id: '192.168.1.201_SN1', ip: '192.168.1.201', serial: 'SN1', lastSeen: now),
          CameraDevice(id: '192.168.1.103_SN3', ip: '192.168.1.103', serial: 'SN3', lastSeen: now),
        ],
      );

      final diff = ScanCompareService.compare(base, target);
      expect(diff.changes.any((c) => c.type == DiffChangeType.ipChanged), isTrue);
      expect(diff.changes.any((c) => c.type == DiffChangeType.added), isTrue);
      expect(diff.changes.any((c) => c.type == DiffChangeType.removed), isTrue);
    });

    test('Subnet calculator, OUI lookup, and Strong Password generator', () {
      final sub = NetworkToolsService.calculateSubnet('192.168.1.50', 24);
      expect(sub, isNotNull);
      expect(sub!.networkAddress, '192.168.1.0');
      expect(sub.broadcastAddress, '192.168.1.255');
      expect(sub.usableHosts, 254);

      expect(OuiDatabase.lookupBrand('A8:31:62:AA:BB:CC'), CameraBrand.imou);
      expect(OuiDatabase.lookupBrand('C0:56:E3:11:22:33'), CameraBrand.hikvision);

      final pwd = CryptoVault.generateStrongPassword(length: 14);
      expect(pwd.length, 14);
    });
  });
}
