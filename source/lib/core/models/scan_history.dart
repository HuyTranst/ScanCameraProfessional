import 'camera_device.dart';

/// Lưu một phiên quét mạng LAN.
class ScanSession {
  final String id;
  final String name;
  final String mode;
  final String subnet;
  final DateTime startedAt;
  final DateTime finishedAt;
  final int deviceCount;
  final String projectId;
  final List<CameraDevice> devices;

  const ScanSession({
    required this.id,
    required this.name,
    required this.mode,
    required this.subnet,
    required this.startedAt,
    required this.finishedAt,
    required this.deviceCount,
    this.projectId = 'default',
    this.devices = const [],
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'mode': mode,
        'subnet': subnet,
        'started_at': startedAt.toIso8601String(),
        'finished_at': finishedAt.toIso8601String(),
        'device_count': deviceCount,
        'project_id': projectId,
      };

  factory ScanSession.fromMap(Map<String, dynamic> map, {List<CameraDevice> devices = const []}) {
    return ScanSession(
      id: map['id'] as String,
      name: map['name'] as String,
      mode: (map['mode'] as String?) ?? 'Scan All',
      subnet: (map['subnet'] as String?) ?? '',
      startedAt: DateTime.parse(map['started_at'] as String),
      finishedAt: DateTime.parse(map['finished_at'] as String),
      deviceCount: (map['device_count'] as int?) ?? devices.length,
      projectId: (map['project_id'] as String?) ?? 'default',
      devices: devices,
    );
  }
}

enum DiffChangeType {
  added('Camera mới'),
  removed('Biến mất'),
  ipChanged('Đổi IP'),
  macChanged('Đổi MAC'),
  portChanged('Đổi Port'),
  firmwareChanged('Đổi Firmware'),
  statusChanged('Đổi trạng thái');

  final String label;
  const DiffChangeType(this.label);
}

class CameraDiffItem {
  final DiffChangeType type;
  final CameraDevice? before;
  final CameraDevice? after;
  final String detail;

  const CameraDiffItem({
    required this.type,
    this.before,
    this.after,
    required this.detail,
  });
}

class ScanComparisonResult {
  final ScanSession baseline;
  final ScanSession target;
  final List<CameraDiffItem> changes;
  final int unchangedCount;

  const ScanComparisonResult({
    required this.baseline,
    required this.target,
    required this.changes,
    required this.unchangedCount,
  });
}
