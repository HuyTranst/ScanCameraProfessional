import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/drivers/onvif_driver.dart';
import '../../core/models/camera_device.dart';
import '../../core/services/camera_config_service.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class BatchConfigScreen extends StatefulWidget {
  const BatchConfigScreen({super.key});

  @override
  State<BatchConfigScreen> createState() => _BatchConfigScreenState();
}

class _BatchConfigScreenState extends State<BatchConfigScreen> {
  final Set<String> _selectedIds = {};
  final TextEditingController _startIpCtrl = TextEditingController(text: '192.168.1.201');
  final TextEditingController _newPassCtrl = TextEditingController();
  bool _busy = false;
  final List<String> _logs = [];

  @override
  void dispose() {
    _startIpCtrl.dispose();
    _newPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmAndRun(String actionTitle, Future<void> Function(List<CameraDevice>) runner) async {
    final state = context.read<AppState>();
    final selected = state.devices.where((d) => _selectedIds.contains(d.id)).toList();
    if (selected.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn ít nhất 1 camera')),
      );
      return;
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: Text('Xác nhận: $actionTitle'),
        content: Text('Bạn chắc chắn muốn thực hiện "$actionTitle" trên ${selected.length} camera đã chọn?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Thực hiện')),
        ],
      ),
    );
    if (ok != true) return;

    setState(() {
      _busy = true;
      _logs.clear();
    });
    await runner(selected);
    await state.refreshAllData();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionHeader(
          title: 'Batch Configuration (${_selectedIds.length} đã chọn)',
          subtitle: 'Đổi IP, đổi Password, đồng bộ thời gian, Reboot, kiểm tra kết nối hàng loạt',
          trailing: TextButton(
            onPressed: () {
              setState(() {
                if (_selectedIds.length == state.devices.length) {
                  _selectedIds.clear();
                } else {
                  _selectedIds.addAll(state.devices.map((e) => e.id));
                }
              });
            },
            child: Text(_selectedIds.length == state.devices.length ? 'Bỏ chọn' : 'Chọn tất cả'),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                TextField(
                  controller: _startIpCtrl,
                  decoration: const InputDecoration(labelText: 'IP bắt đầu (nếu đổi IP hàng loạt)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _newPassCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Mật khẩu mới (nếu đổi Pass hàng loạt)'),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _confirmAndRun('Test Login hàng loạt', (devs) async {
                                for (final d in devs) {
                                  final res = await state.configService.authenticateFromVault(d);
                                  _logs.add('${d.ip}: ${res.message}');
                                }
                              }),
                      icon: const Icon(Icons.verified_user),
                      label: const Text('Test Login'),
                    ),
                    ElevatedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _confirmAndRun('Đổi IP tự tăng', (devs) async {
                                for (int i = 0; i < devs.length; i++) {
                                  final d = devs[i];
                                  final targetIp = CameraConfigService.incrementIp(_startIpCtrl.text.trim(), i);
                                  final creds = await state.db.resolveCredentialsForDevice(d);
                                  final res = await state.configService.changeIp(
                                    device: d,
                                    username: creds.isNotEmpty ? creds.first.username : 'admin',
                                    password: creds.isNotEmpty ? creds.first.password : '',
                                    newIp: targetIp,
                                    subnetMask: d.subnet.isEmpty ? '255.255.255.0' : d.subnet,
                                    gateway: d.gateway.isEmpty ? '192.168.1.1' : d.gateway,
                                    dhcp: false,
                                  );
                                  _logs.add('${d.ip} → $targetIp: ${res.$2}');
                                }
                              }),
                      icon: const Icon(Icons.lan),
                      label: const Text('Đổi IP'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _confirmAndRun('Đồng bộ giờ ONVIF', (devs) async {
                                final onvif = OnvifDriver();
                                for (final d in devs) {
                                  final creds = await state.db.resolveCredentialsForDevice(d);
                                  final ok = await onvif.setSystemDateTimeNow(
                                    ip: d.ip,
                                    port: d.onvifPort,
                                    username: creds.isNotEmpty ? creds.first.username : 'admin',
                                    password: creds.isNotEmpty ? creds.first.password : '',
                                  );
                                  _logs.add('${d.ip} Sync Time: ${ok ? "OK" : "Failed"}');
                                }
                              }),
                      icon: const Icon(Icons.access_time),
                      label: const Text('Sync Time'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _confirmAndRun('Reboot hàng loạt', (devs) async {
                                for (final d in devs) {
                                  final creds = await state.db.resolveCredentialsForDevice(d);
                                  final res = await state.configService.rebootDevice(
                                    device: d,
                                    username: creds.isNotEmpty ? creds.first.username : 'admin',
                                    password: creds.isNotEmpty ? creds.first.password : '',
                                  );
                                  _logs.add('${d.ip} Reboot: ${res.$2}');
                                }
                              }),
                      icon: const Icon(Icons.restart_alt),
                      label: const Text('Reboot'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_logs.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _logs.map((l) => Text(l, style: const TextStyle(fontSize: 12, color: AppTheme.accentCyan))).toList(),
              ),
            ),
          ),
        ...state.devices.map(
          (d) => CheckboxListTile(
            value: _selectedIds.contains(d.id),
            onChanged: (v) {
              setState(() {
                if (v == true) {
                  _selectedIds.add(d.id);
                } else {
                  _selectedIds.remove(d.id);
                }
              });
            },
            title: Text('${d.ip} • ${d.brand.displayName}'),
            subtitle: Text('${d.model} | SN: ${d.serial}'),
          ),
        ),
      ],
    );
  }
}
