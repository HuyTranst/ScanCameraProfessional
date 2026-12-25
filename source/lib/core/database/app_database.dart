import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/camera_device.dart';
import '../models/password_entry.dart';
import '../models/project_model.dart';
import '../models/scan_history.dart';
import '../security/crypto_vault.dart';

/// Cơ sở dữ liệu SQLite trung tâm cho Scan Camera Professional.
/// Dữ liệu mật khẩu luôn được mã hóa AES-256 trước khi ghi xuống đĩa.
class AppDatabase {
  static const _dbName = 'scan_camera_pro.db';
  static const _dbVersion = 1;

  final CryptoVault vault;
  Database? _db;

  AppDatabase(this.vault);

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    final fullPath = p.join(dbPath, _dbName);
    _db = await openDatabase(
      fullPath,
      version: _dbVersion,
      onCreate: _onCreate,
    );
    return _db!;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE projects (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        customer TEXT,
        location TEXT,
        notes TEXT,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      INSERT INTO projects (id, name, customer, location, notes, created_at)
      VALUES ('default', 'Dự án mặc định', '', '', 'Dự án quét mạng LAN mặc định', '${DateTime.now().toIso8601String()}')
    ''');

    await db.execute('''
      CREATE TABLE cameras (
        id TEXT PRIMARY KEY,
        ip TEXT NOT NULL,
        mac TEXT,
        brand TEXT,
        model TEXT,
        serial TEXT,
        device_id TEXT,
        firmware TEXT,
        http_port INTEGER,
        https_port INTEGER,
        rtsp_port INTEGER,
        onvif_port INTEGER,
        sdk_port INTEGER,
        is_online INTEGER,
        is_dhcp INTEGER,
        gateway TEXT,
        subnet TEXT,
        dns TEXT,
        auth_status TEXT,
        response_time_ms INTEGER,
        is_initialized INTEGER,
        init_bitmask INTEGER,
        discovery_source TEXT,
        last_seen TEXT,
        project_id TEXT,
        notes TEXT,
        device_class TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE password_entries (
        id TEXT PRIMARY KEY,
        brand TEXT NOT NULL,
        model TEXT,
        device_id TEXT,
        username TEXT NOT NULL,
        password_enc TEXT NOT NULL,
        note TEXT,
        priority INTEGER NOT NULL DEFAULT 100,
        is_enabled INTEGER NOT NULL DEFAULT 1,
        is_default INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE scan_sessions (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        mode TEXT,
        subnet TEXT,
        started_at TEXT NOT NULL,
        finished_at TEXT NOT NULL,
        device_count INTEGER,
        project_id TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE scan_session_devices (
        session_id TEXT NOT NULL,
        device_id TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        PRIMARY KEY (session_id, device_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE ip_history (
        id TEXT PRIMARY KEY,
        device_id TEXT NOT NULL,
        old_ip TEXT,
        new_ip TEXT,
        old_port INTEGER,
        new_port INTEGER,
        changed_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE config_history (
        id TEXT PRIMARY KEY,
        device_id TEXT,
        device_ip TEXT,
        action TEXT,
        before_json TEXT,
        after_json TEXT,
        success INTEGER,
        message TEXT,
        timestamp TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE technician_notes (
        id TEXT PRIMARY KEY,
        project_id TEXT,
        device_id TEXT,
        title TEXT,
        content TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  // ==================== CAMERAS ====================
  Future<void> upsertCameras(List<CameraDevice> devices) async {
    final db = await database;
    final batch = db.batch();
    for (final dev in devices) {
      batch.insert('cameras', dev.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  Future<List<CameraDevice>> getAllCameras({String? projectId}) async {
    final db = await database;
    final rows = await db.query(
      'cameras',
      where: projectId != null ? 'project_id = ?' : null,
      whereArgs: projectId != null ? [projectId] : null,
      orderBy: 'last_seen DESC',
    );
    return rows.map(CameraDevice.fromMap).toList();
  }

  Future<void> deleteCamera(String id) async {
    final db = await database;
    await db.delete('cameras', where: 'id = ?', whereArgs: [id]);
  }

  // ==================== PASSWORD MANAGER ====================
  Future<void> upsertPasswordEntry(PasswordEntry entry) async {
    final db = await database;
    final encPwd = await vault.encryptText(entry.password);
    await db.insert(
      'password_entries',
      entry.toMap(encPwd),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<PasswordEntry>> getAllPasswordEntries() async {
    final db = await database;
    final rows = await db.query('password_entries', orderBy: 'priority ASC, updated_at DESC');
    final result = <PasswordEntry>[];
    for (final r in rows) {
      final pwd = await vault.decryptText((r['password_enc'] as String?) ?? '');
      result.add(
        PasswordEntry(
          id: r['id'] as String,
          brand: (r['brand'] as String?) ?? '',
          model: (r['model'] as String?) ?? '',
          deviceId: (r['device_id'] as String?) ?? '',
          username: (r['username'] as String?) ?? 'admin',
          password: pwd,
          note: (r['note'] as String?) ?? '',
          priority: (r['priority'] as int?) ?? 100,
          isEnabled: (r['is_enabled'] as int? ?? 1) == 1,
          isDefault: (r['is_default'] as int? ?? 0) == 1,
          createdAt: DateTime.tryParse((r['created_at'] as String?) ?? '') ?? DateTime.now(),
          updatedAt: DateTime.tryParse((r['updated_at'] as String?) ?? '') ?? DateTime.now(),
        ),
      );
    }
    return result;
  }

  Future<void> deletePasswordEntry(String id) async {
    final db = await database;
    await db.delete('password_entries', where: 'id = ?', whereArgs: [id]);
  }

  /// Lấy danh sách tài khoản theo đúng thứ tự ưu tiên:
  /// 1. Tài khoản riêng của camera (deviceId/IP/Serial)
  /// 2. Tài khoản mặc định theo Model
  /// 3. Tài khoản mặc định theo Hãng
  Future<List<PasswordEntry>> resolveCredentialsForDevice(CameraDevice device) async {
    final all = (await getAllPasswordEntries()).where((e) => e.isEnabled).toList();
    final specific = <PasswordEntry>[];
    final byModel = <PasswordEntry>[];
    final byBrand = <PasswordEntry>[];

    final devBrand = device.brand.displayName.toLowerCase();
    final devModel = device.model.toLowerCase();

    for (final e in all) {
      if (e.deviceId.isNotEmpty &&
          (e.deviceId == device.id ||
              e.deviceId == device.serial ||
              e.deviceId == device.deviceId ||
              e.deviceId == device.ip)) {
        specific.add(e);
      } else if (e.model.isNotEmpty &&
          devModel.isNotEmpty &&
          devModel.contains(e.model.toLowerCase())) {
        byModel.add(e);
      } else if (e.brand.toLowerCase() == devBrand ||
          e.brand.toLowerCase() == device.brand.name.toLowerCase() ||
          e.brand.toLowerCase() == 'all') {
        byBrand.add(e);
      }
    }

    int cmp(PasswordEntry a, PasswordEntry b) {
      if (a.isDefault != b.isDefault) return a.isDefault ? -1 : 1;
      return a.priority.compareTo(b.priority);
    }

    specific.sort(cmp);
    byModel.sort(cmp);
    byBrand.sort(cmp);

    return [...specific, ...byModel, ...byBrand];
  }

  // ==================== SCAN HISTORY ====================
  Future<void> saveScanSession(ScanSession session) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert('scan_sessions', session.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      for (final dev in session.devices) {
        await txn.insert(
          'scan_session_devices',
          {
            'session_id': session.id,
            'device_id': dev.id,
            'payload_json': jsonEncode(dev.toMap()),
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<List<ScanSession>> getScanSessions({String? projectId}) async {
    final db = await database;
    final sessions = await db.query(
      'scan_sessions',
      where: projectId != null ? 'project_id = ?' : null,
      whereArgs: projectId != null ? [projectId] : null,
      orderBy: 'started_at DESC',
    );
    final result = <ScanSession>[];
    for (final s in sessions) {
      final sid = s['id'] as String;
      final devRows = await db.query(
        'scan_session_devices',
        where: 'session_id = ?',
        whereArgs: [sid],
      );
      final devices = devRows.map((row) {
        final m = jsonDecode(row['payload_json'] as String) as Map<String, dynamic>;
        return CameraDevice.fromMap(m);
      }).toList();
      result.add(ScanSession.fromMap(s, devices: devices));
    }
    return result;
  }

  Future<void> deleteScanSession(String sessionId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('scan_session_devices', where: 'session_id = ?', whereArgs: [sessionId]);
      await txn.delete('scan_sessions', where: 'id = ?', whereArgs: [sessionId]);
    });
  }

  // ==================== IP & CONFIG HISTORY ====================
  Future<void> recordIpChange({
    required String id,
    required String deviceId,
    required String oldIp,
    required String newIp,
    required int oldPort,
    required int newPort,
  }) async {
    final db = await database;
    await db.insert('ip_history', {
      'id': id,
      'device_id': deviceId,
      'old_ip': oldIp,
      'new_ip': newIp,
      'old_port': oldPort,
      'new_port': newPort,
      'changed_at': DateTime.now().toIso8601String(),
    });
  }

  Future<void> recordConfigHistory(ConfigHistoryEntry entry) async {
    final db = await database;
    await db.insert('config_history', entry.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<ConfigHistoryEntry>> getConfigHistory({int limit = 100}) async {
    final db = await database;
    final rows = await db.query('config_history', orderBy: 'timestamp DESC', limit: limit);
    return rows.map(ConfigHistoryEntry.fromMap).toList();
  }

  // ==================== PROJECTS ====================
  Future<List<ProjectModel>> getProjects() async {
    final db = await database;
    final rows = await db.query('projects', orderBy: 'created_at ASC');
    return rows.map(ProjectModel.fromMap).toList();
  }

  Future<void> upsertProject(ProjectModel project) async {
    final db = await database;
    await db.insert('projects', project.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ==================== BACKUP / RESTORE ====================
  /// Xuất toàn bộ DB ra JSON (mật khẩu giữ nguyên dạng mã hóa, không xuất plaintext).
  Future<String> exportBackupJson() async {
    final db = await database;
    final tables = [
      'projects',
      'cameras',
      'password_entries',
      'scan_sessions',
      'scan_session_devices',
      'ip_history',
      'config_history',
      'technician_notes',
    ];
    final backup = <String, dynamic>{
      'app': 'ScanCameraProfessional',
      'version': _dbVersion,
      'exported_at': DateTime.now().toIso8601String(),
    };
    for (final t in tables) {
      backup[t] = await db.query(t);
    }
    return const JsonEncoder.withIndent('  ').convert(backup);
  }

  Future<int> restoreBackupJson(String jsonStr) async {
    final data = jsonDecode(jsonStr) as Map<String, dynamic>;
    final db = await database;
    int count = 0;
    await db.transaction((txn) async {
      for (final table in [
        'projects',
        'cameras',
        'password_entries',
        'scan_sessions',
        'scan_session_devices',
        'ip_history',
        'config_history',
        'technician_notes',
      ]) {
        final rows = data[table];
        if (rows is List) {
          for (final item in rows) {
            if (item is Map<String, dynamic>) {
              await txn.insert(table, item, conflictAlgorithm: ConflictAlgorithm.replace);
              count++;
            }
          }
        }
      }
    });
    return count;
  }
}
