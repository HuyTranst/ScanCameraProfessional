import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../core/models/camera_device.dart';
import '../../core/models/password_entry.dart';
import '../../core/security/crypto_vault.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class SetPassScreen extends StatefulWidget {
  const SetPassScreen({super.key});

  @override
  State<SetPassScreen> createState() => _SetPassScreenState();
}

class _SetPassScreenState extends State<SetPassScreen> {
  final Uuid _uuid = const Uuid();
  bool _unlocked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final state = context.read<AppState>();
      final ok = await state.unlockVaultIfNeeded();
      if (mounted) setState(() => _unlocked = ok);
    });
  }

  void _openAddEditDialog({PasswordEntry? existing}) {
    final brandCtrl = TextEditingController(text: existing?.brand ?? 'Dahua');
    final modelCtrl = TextEditingController(text: existing?.model ?? '');
    final deviceIdCtrl = TextEditingController(text: existing?.deviceId ?? '');
    final userCtrl = TextEditingController(text: existing?.username ?? 'admin');
    final passCtrl = TextEditingController(text: existing?.password ?? '');
    final noteCtrl = TextEditingController(text: existing?.note ?? '');
    final prioCtrl = TextEditingController(text: '${existing?.priority ?? 10}');
    bool isDefault = existing?.isDefault ?? false;
    bool isEnabled = existing?.isEnabled ?? true;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: AppTheme.bgCard,
          title: Text(existing == null ? 'Thêm tài khoản camera' : 'Sửa tài khoản'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: brandCtrl, decoration: const InputDecoration(labelText: 'Hãng (Brand hoặc All)')),
                const SizedBox(height: 8),
                TextField(controller: modelCtrl, decoration: const InputDecoration(labelText: 'Model (tùy chọn)')),
                const SizedBox(height: 8),
                TextField(controller: deviceIdCtrl, decoration: const InputDecoration(labelText: 'Gán riêng Camera (IP/Serial - tùy chọn)')),
                const SizedBox(height: 8),
                TextField(controller: userCtrl, decoration: const InputDecoration(labelText: 'Username')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: passCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Password'),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Tạo mật khẩu mạnh',
                      icon: const Icon(Icons.auto_awesome, color: AppTheme.accentCyan),
                      onPressed: () {
                        passCtrl.text = CryptoVault.generateStrongPassword();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(controller: prioCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Thứ tự ưu tiên (nhỏ hơn = ưu tiên trước)')),
                const SizedBox(height: 8),
                TextField(controller: noteCtrl, decoration: const InputDecoration(labelText: 'Ghi chú')),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tài khoản mặc định'),
                  value: isDefault,
                  onChanged: (v) => setDlgState(() => isDefault = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Kích hoạt'),
                  value: isEnabled,
                  onChanged: (v) => setDlgState(() => isEnabled = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            ElevatedButton(
              onPressed: () async {
                if (userCtrl.text.trim().isEmpty || passCtrl.text.isEmpty) return;
                final now = DateTime.now();
                final entry = PasswordEntry(
                  id: existing?.id ?? _uuid.v4(),
                  brand: brandCtrl.text.trim(),
                  model: modelCtrl.text.trim(),
                  deviceId: deviceIdCtrl.text.trim(),
                  username: userCtrl.text.trim(),
                  password: passCtrl.text,
                  note: noteCtrl.text.trim(),
                  priority: int.tryParse(prioCtrl.text) ?? 100,
                  isEnabled: isEnabled,
                  isDefault: isDefault,
                  createdAt: existing?.createdAt ?? now,
                  updatedAt: now,
                );
                await context.read<AppState>().savePassword(entry);
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Lưu (Mã hóa AES-256)'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportVault() async {
    final state = context.read<AppState>();
    final items = <Map<String, dynamic>>[];
    for (final e in state.passwords) {
      final enc = await state.vault.encryptText(e.password);
      items.add(e.toExportJson(includeEncryptedPassword: true, encryptedPwd: enc));
    }
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'password_vault_encrypted.json'));
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(items));
    await Share.shareXFiles([XFile(file.path)], text: 'Encrypted Password Vault');
  }

  Future<void> _importVault() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
    if (res == null || res.files.single.path == null) return;
    final raw = await File(res.files.single.path!).readAsString();
    final list = jsonDecode(raw) as List;
    if (!mounted) return;
    final state = context.read<AppState>();
    int imported = 0;
    for (final item in list.whereType<Map<String, dynamic>>()) {
      final enc = (item['password_enc'] as String?) ?? '';
      final pwd = enc.isNotEmpty ? await state.vault.decryptText(enc) : '';
      if (pwd.isEmpty) continue;
      final now = DateTime.now();
      await state.savePassword(PasswordEntry(
        id: (item['id'] as String?) ?? _uuid.v4(),
        brand: (item['brand'] as String?) ?? 'Dahua',
        model: (item['model'] as String?) ?? '',
        deviceId: (item['device_id'] as String?) ?? '',
        username: (item['username'] as String?) ?? 'admin',
        password: pwd,
        note: (item['note'] as String?) ?? '',
        priority: (item['priority'] as int?) ?? 100,
        isEnabled: (item['is_enabled'] as bool?) ?? true,
        isDefault: (item['is_default'] as bool?) ?? false,
        createdAt: now,
        updatedAt: now,
      ));
      imported++;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã import $imported tài khoản')),
      );
    }
  }

  void _openChangePasswordModal(List<CameraDevice> devices) {
    final newPassCtrl = TextEditingController(text: CryptoVault.generateStrongPassword());
    final oldPassCtrl = TextEditingController();
    final userCtrl = TextEditingController(text: 'admin');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: Text('Đổi mật khẩu (${devices.length} camera)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: userCtrl, decoration: const InputDecoration(labelText: 'Username')),
            const SizedBox(height: 8),
            TextField(controller: oldPassCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Mật khẩu cũ (để trống nếu lấy từ Vault)')),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(controller: newPassCtrl, decoration: const InputDecoration(labelText: 'Mật khẩu mới')),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: AppTheme.accentCyan),
                  onPressed: () => newPassCtrl.text = CryptoVault.generateStrongPassword(),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          ElevatedButton(
            onPressed: () async {
              final state = context.read<AppState>();
              int ok = 0;
              for (final d in devices) {
                String oldP = oldPassCtrl.text;
                if (oldP.isEmpty) {
                  final creds = await state.db.resolveCredentialsForDevice(d);
                  if (creds.isNotEmpty) oldP = creds.first.password;
                }
                final res = await state.configService.changePassword(
                  device: d,
                  username: userCtrl.text.trim(),
                  oldPassword: oldP,
                  newPassword: newPassCtrl.text,
                  autoSaveToVault: true,
                );
                if (res.$1) ok++;
              }
              await state.refreshAllData();
              if (ctx.mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Đổi mật khẩu thành công $ok/${devices.length} camera')),
                );
              }
            },
            child: const Text('Thực thi'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (state.lockPasswordManager && !state.passwordVaultUnlocked && !_unlocked) {
      return Center(
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.fingerprint, size: 54, color: AppTheme.accentCyan),
                const SizedBox(height: 12),
                const Text('Default Password Manager đang khóa', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                const Text('Xác thực sinh trắc học / mã PIN thiết bị để truy cập kho mật khẩu.', textAlign: TextAlign.center, style: TextStyle(color: AppTheme.textSecondary)),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () async {
                    final ok = await state.unlockVaultIfNeeded();
                    if (mounted) setState(() => _unlocked = ok);
                  },
                  icon: const Icon(Icons.lock_open),
                  label: const Text('Mở khóa'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionHeader(
          title: 'SET PASS — Default Password Manager',
          subtitle: 'Mã hóa AES-256 • Keystore/Keychain • Ưu tiên: Camera riêng → Model → Hãng',
          trailing: ElevatedButton.icon(
            onPressed: () => _openAddEditDialog(),
            icon: const Icon(Icons.add),
            label: const Text('Thêm'),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _importVault,
              icon: const Icon(Icons.upload_file),
              label: const Text('Import'),
            ),
            OutlinedButton.icon(
              onPressed: state.passwords.isEmpty ? null : _exportVault,
              icon: const Icon(Icons.download),
              label: const Text('Export'),
            ),
            ElevatedButton.icon(
              onPressed: state.devices.isEmpty ? null : () => _openChangePasswordModal(state.devices),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
              icon: const Icon(Icons.password),
              label: Text('Đổi Pass hàng loạt (${state.devices.length})'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (state.passwords.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Chưa có tài khoản nào. Nhấn "Thêm" để lưu tài khoản camera (không hardcode mật khẩu).',
                  style: TextStyle(color: AppTheme.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          )
        else
          ...state.passwords.map(
            (e) => Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: e.isEnabled ? AppTheme.accentCyan.withValues(alpha: 0.2) : AppTheme.bgElevated,
                  child: Icon(Icons.vpn_key, color: e.isEnabled ? AppTheme.accentCyan : AppTheme.textMuted, size: 18),
                ),
                title: Row(
                  children: [
                    Text('${e.brand} • ${e.username}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(width: 8),
                    if (e.isDefault) const StatusBadge(label: 'DEFAULT', color: AppTheme.accentEmerald),
                  ],
                ),
                subtitle: Text(
                  'Ưu tiên: ${e.priority} | Model: ${e.model.isEmpty ? "Tất cả" : e.model} | Camera: ${e.deviceId.isEmpty ? "Chung" : e.deviceId}\n${e.note}',
                  style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'edit') {
                      _openAddEditDialog(existing: e);
                    } else if (v == 'toggle') {
                      await state.savePassword(e.copyWith(isEnabled: !e.isEnabled));
                    } else if (v == 'delete') {
                      await state.deletePassword(e.id);
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Sửa')),
                    PopupMenuItem(value: 'toggle', child: Text(e.isEnabled ? 'Tắt' : 'Bật')),
                    const PopupMenuItem(value: 'delete', child: Text('Xóa')),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
