/// Danh sách hãng camera hỗ trợ nhận diện đa giao thức.
enum CameraBrand {
  dahua('Dahua'),
  hikvision('Hikvision'),
  imou('Imou'),
  kbvision('KBVision'),
  ezviz('Ezviz'),
  tplinkVigi('TP-Link VIGI'),
  axis('Axis'),
  uniview('Uniview'),
  tiandy('Tiandy'),
  reolink('Reolink'),
  vivotek('Vivotek'),
  bosch('Bosch'),
  panasonic('Panasonic'),
  hanwha('Hanwha'),
  provisionIsr('Provision-ISR'),
  onvif('ONVIF'),
  unknown('Unknown');

  final String displayName;
  const CameraBrand(this.displayName);

  static CameraBrand fromString(String? value) {
    if (value == null || value.isEmpty) return CameraBrand.unknown;
    final lower = value.toLowerCase();
    for (final b in CameraBrand.values) {
      if (lower.contains(b.displayName.toLowerCase()) ||
          lower == b.name.toLowerCase()) {
        return b;
      }
    }
    if (lower.contains('lechange') || lower == 'lc') return CameraBrand.imou;
    if (lower.contains('vigi') || lower.contains('tp-link')) {
      return CameraBrand.tplinkVigi;
    }
    if (lower.contains('provision')) return CameraBrand.provisionIsr;
    if (lower.contains('samsung') || lower.contains('wisenet')) {
      return CameraBrand.hanwha;
    }
    return CameraBrand.unknown;
  }
}

enum AuthStatus {
  untested('Chưa kiểm tra'),
  authenticated('Đã xác thực'),
  authFailed('Sai tài khoản'),
  uninitialized('Chưa kích hoạt'),
  locked('Tạm khóa / Chờ');

  final String label;
  const AuthStatus(this.label);
}

/// Model chuẩn của một thiết bị Camera IP trong hệ thống.
/// Khóa định danh [id] gắn liền với IP và Serial để tránh ghi đè khi camera có 2 card mạng.
class CameraDevice {
  final String id;
  final String ip;
  final String mac;
  final CameraBrand brand;
  final String model;
  final String serial;
  final String deviceId;
  final String firmware;
  final int httpPort;
  final int httpsPort;
  final int rtspPort;
  final int onvifPort;
  final int sdkPort;
  final bool isOnline;
  final bool isDhcp;
  final String gateway;
  final String subnet;
  final String dns;
  final AuthStatus authStatus;
  final int responseTimeMs;
  final bool isInitialized;
  final int initBitmask;
  final String discoverySource;
  final DateTime lastSeen;
  final String projectId;
  final String notes;
  final String deviceClass;

  const CameraDevice({
    required this.id,
    required this.ip,
    this.mac = '',
    this.brand = CameraBrand.unknown,
    this.model = '',
    this.serial = '',
    this.deviceId = '',
    this.firmware = '',
    this.httpPort = 80,
    this.httpsPort = 443,
    this.rtspPort = 554,
    this.onvifPort = 80,
    this.sdkPort = 0,
    this.isOnline = true,
    this.isDhcp = true,
    this.gateway = '',
    this.subnet = '255.255.255.0',
    this.dns = '',
    this.authStatus = AuthStatus.untested,
    this.responseTimeMs = 0,
    this.isInitialized = true,
    this.initBitmask = 0,
    this.discoverySource = 'LAN',
    required this.lastSeen,
    this.projectId = 'default',
    this.notes = '',
    this.deviceClass = 'IPC',
  });

  static String buildId(String ip, String serial) {
    final cleanSn = serial.trim().isEmpty ? 'NOSN' : serial.trim();
    return '${ip.trim()}_$cleanSn';
  }

  CameraDevice copyWith({
    String? id,
    String? ip,
    String? mac,
    CameraBrand? brand,
    String? model,
    String? serial,
    String? deviceId,
    String? firmware,
    int? httpPort,
    int? httpsPort,
    int? rtspPort,
    int? onvifPort,
    int? sdkPort,
    bool? isOnline,
    bool? isDhcp,
    String? gateway,
    String? subnet,
    String? dns,
    AuthStatus? authStatus,
    int? responseTimeMs,
    bool? isInitialized,
    int? initBitmask,
    String? discoverySource,
    DateTime? lastSeen,
    String? projectId,
    String? notes,
    String? deviceClass,
  }) {
    return CameraDevice(
      id: id ?? this.id,
      ip: ip ?? this.ip,
      mac: mac ?? this.mac,
      brand: brand ?? this.brand,
      model: model ?? this.model,
      serial: serial ?? this.serial,
      deviceId: deviceId ?? this.deviceId,
      firmware: firmware ?? this.firmware,
      httpPort: httpPort ?? this.httpPort,
      httpsPort: httpsPort ?? this.httpsPort,
      rtspPort: rtspPort ?? this.rtspPort,
      onvifPort: onvifPort ?? this.onvifPort,
      sdkPort: sdkPort ?? this.sdkPort,
      isOnline: isOnline ?? this.isOnline,
      isDhcp: isDhcp ?? this.isDhcp,
      gateway: gateway ?? this.gateway,
      subnet: subnet ?? this.subnet,
      dns: dns ?? this.dns,
      authStatus: authStatus ?? this.authStatus,
      responseTimeMs: responseTimeMs ?? this.responseTimeMs,
      isInitialized: isInitialized ?? this.isInitialized,
      initBitmask: initBitmask ?? this.initBitmask,
      discoverySource: discoverySource ?? this.discoverySource,
      lastSeen: lastSeen ?? this.lastSeen,
      projectId: projectId ?? this.projectId,
      notes: notes ?? this.notes,
      deviceClass: deviceClass ?? this.deviceClass,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'ip': ip,
        'mac': mac,
        'brand': brand.name,
        'model': model,
        'serial': serial,
        'device_id': deviceId,
        'firmware': firmware,
        'http_port': httpPort,
        'https_port': httpsPort,
        'rtsp_port': rtspPort,
        'onvif_port': onvifPort,
        'sdk_port': sdkPort,
        'is_online': isOnline ? 1 : 0,
        'is_dhcp': isDhcp ? 1 : 0,
        'gateway': gateway,
        'subnet': subnet,
        'dns': dns,
        'auth_status': authStatus.name,
        'response_time_ms': responseTimeMs,
        'is_initialized': isInitialized ? 1 : 0,
        'init_bitmask': initBitmask,
        'discovery_source': discoverySource,
        'last_seen': lastSeen.toIso8601String(),
        'project_id': projectId,
        'notes': notes,
        'device_class': deviceClass,
      };

  factory CameraDevice.fromMap(Map<String, dynamic> map) => CameraDevice(
        id: map['id'] as String,
        ip: map['ip'] as String,
        mac: (map['mac'] as String?) ?? '',
        brand: CameraBrand.fromString(map['brand'] as String?),
        model: (map['model'] as String?) ?? '',
        serial: (map['serial'] as String?) ?? '',
        deviceId: (map['device_id'] as String?) ?? '',
        firmware: (map['firmware'] as String?) ?? '',
        httpPort: (map['http_port'] as int?) ?? 80,
        httpsPort: (map['https_port'] as int?) ?? 443,
        rtspPort: (map['rtsp_port'] as int?) ?? 554,
        onvifPort: (map['onvif_port'] as int?) ?? 80,
        sdkPort: (map['sdk_port'] as int?) ?? 0,
        isOnline: (map['is_online'] as int? ?? 1) == 1,
        isDhcp: (map['is_dhcp'] as int? ?? 1) == 1,
        gateway: (map['gateway'] as String?) ?? '',
        subnet: (map['subnet'] as String?) ?? '255.255.255.0',
        dns: (map['dns'] as String?) ?? '',
        authStatus: AuthStatus.values.firstWhere(
          (e) => e.name == map['auth_status'],
          orElse: () => AuthStatus.untested,
        ),
        responseTimeMs: (map['response_time_ms'] as int?) ?? 0,
        isInitialized: (map['is_initialized'] as int? ?? 1) == 1,
        initBitmask: (map['init_bitmask'] as int?) ?? 0,
        discoverySource: (map['discovery_source'] as String?) ?? 'LAN',
        lastSeen: DateTime.tryParse((map['last_seen'] as String?) ?? '') ??
            DateTime.now(),
        projectId: (map['project_id'] as String?) ?? 'default',
        notes: (map['notes'] as String?) ?? '',
        deviceClass: (map['device_class'] as String?) ?? 'IPC',
      );
}
