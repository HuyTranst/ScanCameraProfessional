import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../database/app_database.dart';
import '../models/camera_device.dart';
import '../models/password_entry.dart';
import '../models/project_model.dart';
import '../models/scan_history.dart';
import '../scanner/scan_engine.dart';
import '../security/crypto_vault.dart';
import '../services/camera_config_service.dart';
import '../services/imou_dolynk_service.dart';

/// State trung tâm của ứng dụng Scan Camera Professional.
class AppState extends ChangeNotifier {
  final CryptoVault vault;
  final AppDatabase db;
  final ScanEngine scanEngine;
  late final CameraConfigService configService;
  late final ImouDoLynkService imouService;

  final Uuid _uuid = const Uuid();

  List<CameraDevice> devices = [];
  List<PasswordEntry> passwords = [];
  List<ScanSession> scanHistory = [];
  List<ProjectModel> projects = [];
  List<ConfigHistoryEntry> configHistory = [];
  String activeProjectId = 'default';

  bool isScanning = false;
  ScanProgress scanProgress = const ScanProgress(phase: 'Sẵn sàng', progress: 0, foundCount: 0);

  bool passwordVaultUnlocked = false;
  bool lockPasswordManager = true;

  AppState({
    required this.vault,
    required this.db,
    required this.scanEngine,
  }) {
    configService = CameraConfigService(db);
    imouService = ImouDoLynkService(vault: vault);
  }

  Future<void> initialize() async {
    projects = await db.getProjects();
    devices = await db.getAllCameras(projectId: activeProjectId);
    passwords = await db.getAllPasswordEntries();
    scanHistory = await db.getScanSessions(projectId: activeProjectId);
    configHistory = await db.getConfigHistory();
    await imouService.loadSavedCredentials();
    notifyListeners();
  }

  Future<void> startScan({
    required ScanMode mode,
    CameraBrand? targetBrand,
    List<String> customTargets = const [],
    List<String> multiSubnets = const [],
  }) async {
    if (isScanning) return;
    isScanning = true;
    final startedAt = DateTime.now();
    final Map<String, CameraDevice> liveMap = {};
    scanProgress = const ScanProgress(phase: 'Đang khởi tạo bộ quét...', progress: 0.05, foundCount: 0);
    notifyListeners();

    try {
      final localNet = await scanEngine.detectLocalNetwork();
      final results = await scanEngine.runScan(
        mode: mode,
        targetBrand: targetBrand,
        customTargets: customTargets,
        multiSubnets: multiSubnets,
        onProgress: (p) {
          scanProgress = p;
          notifyListeners();
        },
        onDeviceFound: (dev) {
          final withProj = dev.copyWith(projectId: activeProjectId);
          liveMap[withProj.ip] = withProj;
          devices = liveMap.values.toList();
          notifyListeners();
        },
      );

      final finalDevices = results.map((d) => d.copyWith(projectId: activeProjectId)).toList();
      devices = finalDevices;
      await db.upsertCameras(finalDevices);

      final session = ScanSession(
        id: _uuid.v4(),
        name: '${mode.label} (${finalDevices.length} thiết bị)',
        mode: mode.label,
        subnet: '${localNet.subnetPrefix}.0/24',
        startedAt: startedAt,
        finishedAt: DateTime.now(),
        deviceCount: finalDevices.length,
        projectId: activeProjectId,
        devices: finalDevices,
      );
      await db.saveScanSession(session);
      scanHistory = await db.getScanSessions(projectId: activeProjectId);
    } finally {
      isScanning = false;
      notifyListeners();
    }
  }

  void stopScan() {
    scanEngine.cancel();
    isScanning = false;
    notifyListeners();
  }

  Future<bool> unlockVaultIfNeeded() async {
    if (!lockPasswordManager || passwordVaultUnlocked) return true;
    final ok = await vault.authenticateBiometric();
    passwordVaultUnlocked = ok;
    notifyListeners();
    return ok;
  }

  Future<void> savePassword(PasswordEntry entry) async {
    await db.upsertPasswordEntry(entry);
    passwords = await db.getAllPasswordEntries();
    notifyListeners();
  }

  Future<void> deletePassword(String id) async {
    await db.deletePasswordEntry(id);
    passwords = await db.getAllPasswordEntries();
    notifyListeners();
  }

  Future<void> refreshAllData() async {
    devices = await db.getAllCameras(projectId: activeProjectId);
    passwords = await db.getAllPasswordEntries();
    scanHistory = await db.getScanSessions(projectId: activeProjectId);
    configHistory = await db.getConfigHistory();
    projects = await db.getProjects();
    notifyListeners();
  }

  Future<void> switchProject(String projectId) async {
    activeProjectId = projectId;
    await refreshAllData();
  }

  Future<void> createProject(ProjectModel project) async {
    await db.upsertProject(project);
    projects = await db.getProjects();
    activeProjectId = project.id;
    await refreshAllData();
  }
}
