import '../models/camera_device.dart';
import '../models/scan_history.dart';

/// So sánh hai phiên quét bất kỳ theo thứ tự ưu tiên:
/// Serial -> MAC -> Device ID -> IP.
class ScanCompareService {
  static String _identityKey(CameraDevice d) {
    if (d.serial.trim().isNotEmpty) return 'SN:${d.serial.trim().toUpperCase()}';
    if (d.mac.trim().isNotEmpty) return 'MAC:${d.mac.trim().toUpperCase()}';
    if (d.deviceId.trim().isNotEmpty) return 'ID:${d.deviceId.trim().toUpperCase()}';
    return 'IP:${d.ip.trim()}';
  }

  static ScanComparisonResult compare(ScanSession baseline, ScanSession target) {
    final baseMap = <String, CameraDevice>{};
    for (final d in baseline.devices) {
      baseMap[_identityKey(d)] = d;
    }

    final targetMap = <String, CameraDevice>{};
    for (final d in target.devices) {
      targetMap[_identityKey(d)] = d;
    }

    final changes = <CameraDiffItem>[];
    int unchanged = 0;

    for (final entry in targetMap.entries) {
      final before = baseMap[entry.key];
      final after = entry.value;
      if (before == null) {
        changes.add(CameraDiffItem(
          type: DiffChangeType.added,
          after: after,
          detail: 'Thiết bị mới xuất hiện tại ${after.ip} (${after.brand.displayName})',
        ));
        continue;
      }

      bool modified = false;
      if (before.ip != after.ip) {
        modified = true;
        changes.add(CameraDiffItem(
          type: DiffChangeType.ipChanged,
          before: before,
          after: after,
          detail: '${before.ip} → ${after.ip}',
        ));
      }
      if (before.mac.isNotEmpty && after.mac.isNotEmpty && before.mac != after.mac) {
        modified = true;
        changes.add(CameraDiffItem(
          type: DiffChangeType.macChanged,
          before: before,
          after: after,
          detail: '${before.mac} → ${after.mac}',
        ));
      }
      if (before.httpPort != after.httpPort ||
          before.rtspPort != after.rtspPort ||
          before.sdkPort != after.sdkPort) {
        modified = true;
        changes.add(CameraDiffItem(
          type: DiffChangeType.portChanged,
          before: before,
          after: after,
          detail: 'HTTP ${before.httpPort}→${after.httpPort}, RTSP ${before.rtspPort}→${after.rtspPort}',
        ));
      }
      if (before.firmware != after.firmware &&
          before.firmware.isNotEmpty &&
          after.firmware.isNotEmpty) {
        modified = true;
        changes.add(CameraDiffItem(
          type: DiffChangeType.firmwareChanged,
          before: before,
          after: after,
          detail: '${before.firmware} → ${after.firmware}',
        ));
      }
      if (before.isOnline != after.isOnline) {
        modified = true;
        changes.add(CameraDiffItem(
          type: DiffChangeType.statusChanged,
          before: before,
          after: after,
          detail: '${before.isOnline ? "Online" : "Offline"} → ${after.isOnline ? "Online" : "Offline"}',
        ));
      }

      if (!modified) unchanged++;
    }

    for (final entry in baseMap.entries) {
      if (!targetMap.containsKey(entry.key)) {
        final lost = entry.value;
        changes.add(CameraDiffItem(
          type: DiffChangeType.removed,
          before: lost,
          detail: 'Không còn thấy thiết bị ${lost.ip} (${lost.model})',
        ));
      }
    }

    return ScanComparisonResult(
      baseline: baseline,
      target: target,
      changes: changes,
      unchangedCount: unchanged,
    );
  }
}
