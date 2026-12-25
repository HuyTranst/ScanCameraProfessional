class ProjectModel {
  final String id;
  final String name;
  final String customer;
  final String location;
  final String notes;
  final DateTime createdAt;

  const ProjectModel({
    required this.id,
    required this.name,
    this.customer = '',
    this.location = '',
    this.notes = '',
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'customer': customer,
        'location': location,
        'notes': notes,
        'created_at': createdAt.toIso8601String(),
      };

  factory ProjectModel.fromMap(Map<String, dynamic> map) => ProjectModel(
        id: map['id'] as String,
        name: map['name'] as String,
        customer: (map['customer'] as String?) ?? '',
        location: (map['location'] as String?) ?? '',
        notes: (map['notes'] as String?) ?? '',
        createdAt: DateTime.tryParse((map['created_at'] as String?) ?? '') ??
            DateTime.now(),
      );
}

class ConfigHistoryEntry {
  final String id;
  final String deviceId;
  final String deviceIp;
  final String action;
  final String beforeJson;
  final String afterJson;
  final bool success;
  final String message;
  final DateTime timestamp;

  const ConfigHistoryEntry({
    required this.id,
    required this.deviceId,
    required this.deviceIp,
    required this.action,
    required this.beforeJson,
    required this.afterJson,
    required this.success,
    required this.message,
    required this.timestamp,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'device_id': deviceId,
        'device_ip': deviceIp,
        'action': action,
        'before_json': beforeJson,
        'after_json': afterJson,
        'success': success ? 1 : 0,
        'message': message,
        'timestamp': timestamp.toIso8601String(),
      };

  factory ConfigHistoryEntry.fromMap(Map<String, dynamic> map) => ConfigHistoryEntry(
        id: map['id'] as String,
        deviceId: (map['device_id'] as String?) ?? '',
        deviceIp: (map['device_ip'] as String?) ?? '',
        action: (map['action'] as String?) ?? '',
        beforeJson: (map['before_json'] as String?) ?? '',
        afterJson: (map['after_json'] as String?) ?? '',
        success: (map['success'] as int? ?? 1) == 1,
        message: (map['message'] as String?) ?? '',
        timestamp: DateTime.tryParse((map['timestamp'] as String?) ?? '') ??
            DateTime.now(),
      );
}
