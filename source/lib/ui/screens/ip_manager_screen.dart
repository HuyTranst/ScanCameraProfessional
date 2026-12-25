import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/camera_device.dart';
import '../../core/services/camera_config_service.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class IpManagerScreen extends StatefulWidget {
  const IpManagerScreen({super.key});

  @override
  State<IpManagerScreen> createState() => _IpManagerScreenState();
}

class _IpManagerScreenState extends State<IpManagerScreen> {
  CameraDevice? _selected;
  final TextEditingController _newIpCtrl = TextEditingController();
  final TextEditingController _subnetCtrl = TextEditingController(text: '255.255.255.0');
  final TextEditingController _gwCtrl = TextEditingController(text: '192.168.1.1');
  final TextEditingController _httpPortCtrl = TextEditingController(text: '80');
  final TextEditingController _rtspPortCtrl = TextEditingController(text: '554');
  final TextEditingController _userCtrl = TextEditingController(text: 'admin');
  final TextEditingController _passCtrl = TextEditingController();

  // Batch auto-increment IP
  final TextEditingController _batchStartIpCtrl = TextEditingController(text: '192.168.1.201');
  bool _dhcp = false;
  bool _busy = false;
  String _statusMsg = '';

  @override
  void dispose() {
    _newIpCtrl.dispose();
    _subnetCtrl.dispose();
    _gwCtrl.dispose();
    _httpPortCtrl.dispose();
    _rtspPortCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    _batchStartIpCtrl.dispose();
    super.dispose();
  }

  Future<void> _selectDevice(CameraDevice d) async {
    final state = context.read<AppState>();
    final creds = await state.db.resolveCredentialsForDevice(d);
    setState(() {
      _selected = d;
      _newIpCtrl.text = d.ip;
      _subnetCtrl.text = d.subnet.isEmpty ? '255.255.255.0' : d.subnet;
      _gwCtrl.text = d.gateway.isEmpty ? '192.168.1.1' : d.gateway;
      _httpPortCtrl.text = '${d.httpPort}';
      _rtspPortCtrl.text = '${d.rtspPort}';
      _dhcp = d.isDhcp;
      if (creds.isNotEmpty) {
        _userCtrl.text = creds.first.username;
        _passCtrl.text = creds.first.password;
      }
    });
  }

  Future<void> _applySingleIp() async {
    if (_selected == null) return;
    setState(() {
      _busy = true;
      _statusMsg = 'Đang kiểm tra xung đột và cập nhật IP...';
    });

    final state = context.read<AppState>();
    final res = await state.configService.changeIp(
      device: _selected!,
      username: _userCtrl.text.trim(),
      password: _passCtrl.text,
      newIp: _newIpCtrl.text.trim(),
      subnetMask: _subnetCtrl.text.trim(),
      gateway: _gwCtrl.text.trim(),
      dhcp: _dhcp,
    );

    await state.refreshAllData();
    if (mounted) {
      setState(() {
        _busy = false;
        _statusMsg = res.$2;
      });
    }
  }

  Future<void> _applyPorts() async {
    if (_selected == null) return;
    setState(() => _busy = true);
    final state = context.read<AppState>();
    final res = await state.configService.changePorts(
      device: _selected!,
      username: _userCtrl.text.trim(),
      password: _passCtrl.text,
      newHttpPort: int.tryParse(_httpPortCtrl.text.trim()),
      newRtspPort: int.tryParse(_rtspPortCtrl.text.trim()),
    );
    await state.refreshAllData();
    if (mounted) {
      setState(() {
        _busy = false;
        _statusMsg = res.$2;
      });
    }
  }

  Future<void> _applyBatchAutoIncrement() async {
    final state = context.read<AppState>();
    if (state.devices.isEmpty) return;

    setState(() {
      _busy = true;
      _statusMsg = 'Đang đổi IP hàng loạt...';
    });

    int okCount = 0;
    final logs = <String>[];
    final startIp = _batchStartIpCtrl.text.trim();

    for (int i = 0; i < state.devices.length; i++) {
      final dev = state.devices[i];
      final targetIp = CameraConfigService.incrementIp(startIp, i);
      final creds = await state.db.resolveCredentialsForDevice(dev);
      final user = creds.isNotEmpty ? creds.first.username : _userCtrl.text.trim();
      final pwd = creds.isNotEmpty ? creds.first.password : _passCtrl.text;

      final res = await state.configService.changeIp(
        device: dev,
        username: user,
        password: pwd,
        newIp: targetIp,
        subnetMask: _subnetCtrl.text.trim(),
        gateway: _gwCtrl.text.trim(),
        dhcp: false,
      );
      if (res.$1) okCount++;
      logs.add('${dev.ip} → $targetIp: ${res.$1 ? "OK" : res.$2}');
    }

    await state.refreshAllData();
    if (mounted) {
      setState(() {
        _busy = false;
        _statusMsg = 'Hoàn tất: $okCount/${state.devices.length} thành công.\n${logs.join('\n')}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionHeader(
          title: 'IP Manager & Đổi Port',
          subtitle: 'Đọc/Đổi IP, Subnet, Gateway, DHCP, kiểm tra trùng IP và đổi IP hàng loạt tự tăng',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<CameraDevice>(
                  initialValue: state.devices.contains(_selected) ? _selected : null,
                  decoration: const InputDecoration(labelText: 'Chọn Camera cần cấu hình'),
                  items: state.devices
                      .map((d) => DropdownMenuItem(
                            value: d,
                            child: Text('${d.ip} • ${d.brand.displayName} (${d.model})'),
                          ))
                      .toList(),
                  onChanged: (d) {
                    if (d != null) _selectDevice(d);
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _userCtrl,
                        decoration: const InputDecoration(labelText: 'Username'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _passCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Password'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Sử dụng DHCP (IP động)'),
                  value: _dhcp,
                  onChanged: (v) => setState(() => _dhcp = v),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _newIpCtrl,
                        enabled: !_dhcp,
                        decoration: const InputDecoration(labelText: 'IP mới'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _subnetCtrl,
                        enabled: !_dhcp,
                        decoration: const InputDecoration(labelText: 'Subnet Mask'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _gwCtrl,
                  enabled: !_dhcp,
                  decoration: const InputDecoration(labelText: 'Default Gateway'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _busy || _selected == null ? null : _applySingleIp,
                        icon: const Icon(Icons.save),
                        label: const Text('Áp dụng IP'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy || _selected == null ? null : _applyPorts,
                        icon: const Icon(Icons.settings_ethernet),
                        label: const Text('Đổi Port'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _httpPortCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'HTTP Port'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _rtspPortCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'RTSP Port'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        const SectionHeader(
          title: 'Đổi IP Hàng Loạt (Tự tăng IP)',
          subtitle: 'Ví dụ: 192.168.1.201 → .202 → .203 với kiểm tra xung đột IP',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                TextField(
                  controller: _batchStartIpCtrl,
                  decoration: const InputDecoration(labelText: 'IP bắt đầu (Auto-increment)'),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _busy || state.devices.isEmpty ? null : _applyBatchAutoIncrement,
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
                    icon: const Icon(Icons.auto_fix_high),
                    label: Text('Đổi IP hàng loạt (${state.devices.length} camera)'),
                  ),
                ),
              ],
            ),
          ),
        ),

        if (_statusMsg.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(_statusMsg, style: const TextStyle(color: AppTheme.accentCyan, fontSize: 12)),
            ),
          ),
      ],
    );
  }
}
