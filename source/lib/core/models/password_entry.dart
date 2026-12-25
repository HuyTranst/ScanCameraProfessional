/// Tài khoản camera trong Default Password Manager (SET PASS).
/// Mật khẩu luôn được mã hóa AES-256 trước khi lưu xuống SQLite; không bao giờ hardcode.
class PasswordEntry {
  final String id;
  final String brand;
  final String model;
  final String deviceId; // Gán riêng cho từng camera nếu khác rỗng
  final String username;
  final String password; // Plaintext chỉ giữ trong bộ nhớ khi mở khóa
  final String note;
  final int priority;
  final bool isEnabled;
  final bool isDefault;
  final DateTime createdAt;
  final DateTime updatedAt;

  const PasswordEntry({
    required this.id,
    required this.brand,
    this.model = '',
    this.deviceId = '',
    required this.username,
    required this.password,
    this.note = '',
    this.priority = 100,
    this.isEnabled = true,
    this.isDefault = false,
    required this.createdAt,
    required this.updatedAt,
  });

  PasswordEntry copyWith({
    String? id,
    String? brand,
    String? model,
    String? deviceId,
    String? username,
    String? password,
    String? note,
    int? priority,
    bool? isEnabled,
    bool? isDefault,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return PasswordEntry(
      id: id ?? this.id,
      brand: brand ?? this.brand,
      model: model ?? this.model,
      deviceId: deviceId ?? this.deviceId,
      username: username ?? this.username,
      password: password ?? this.password,
      note: note ?? this.note,
      priority: priority ?? this.priority,
      isEnabled: isEnabled ?? this.isEnabled,
      isDefault: isDefault ?? this.isDefault,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap(String encryptedPassword) => {
        'id': id,
        'brand': brand,
        'model': model,
        'device_id': deviceId,
        'username': username,
        'password_enc': encryptedPassword,
        'note': note,
        'priority': priority,
        'is_enabled': isEnabled ? 1 : 0,
        'is_default': isDefault ? 1 : 0,
        'created_at': createdAt.toIso8601String(),
        'updated_at': updatedAt.toIso8601String(),
      };

  /// Export an toàn: tùy chọn ẩn mật khẩu hoặc mã hóa khi xuất
  Map<String, dynamic> toExportJson({required bool includeEncryptedPassword, String? encryptedPwd}) => {
        'id': id,
        'brand': brand,
        'model': model,
        'device_id': deviceId,
        'username': username,
        if (includeEncryptedPassword && encryptedPwd != null) 'password_enc': encryptedPwd,
        'note': note,
        'priority': priority,
        'is_enabled': isEnabled,
        'is_default': isDefault,
      };
}
