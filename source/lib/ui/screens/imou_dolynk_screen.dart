import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/services/imou_dolynk_service.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class ImouDoLynkScreen extends StatefulWidget {
  const ImouDoLynkScreen({super.key});

  @override
  State<ImouDoLynkScreen> createState() => _ImouDoLynkScreenState();
}

class _ImouDoLynkScreenState extends State<ImouDoLynkScreen> {
  final TextEditingController _appIdCtrl = TextEditingController();
  final TextEditingController _appSecretCtrl = TextEditingController();
  String _selectedHost = ImouDoLynkService.dataCenterHosts.values.first;
  bool _loading = false;
  String _status = '';
  List<ImouDeviceInfo> _cloudDevices = [];
  String _selectedModelForMatrix = 'Ranger 2 (IPC-A22EP)';

  @override
  void initState() {
    super.initState();
    final svc = context.read<AppState>().imouService;
    _appIdCtrl.text = svc.appId;
    _appSecretCtrl.text = svc.appSecret;
    if (ImouDoLynkService.dataCenterHosts.values.contains(svc.baseUrl)) {
      _selectedHost = svc.baseUrl;
    }
  }

  @override
  void dispose() {
    _appIdCtrl.dispose();
    _appSecretCtrl.dispose();
    super.dispose();
  }

  Future<void> _loginAndFetch() async {
    setState(() {
      _loading = true;
      _status = 'Đang xác thực Imou OpenAPI (MD5 sign)...';
    });
    try {
      final svc = context.read<AppState>().imouService;
      await svc.authenticate(
        appId: _appIdCtrl.text.trim(),
        appSecret: _appSecretCtrl.text.trim(),
        customBaseUrl: _selectedHost,
      );
      final list = await svc.fetchDeviceList();
      if (mounted) {
        setState(() {
          _cloudDevices = list;
          _status = 'Xác thực thành công! Tìm thấy ${list.length} thiết bị Imou.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _status = 'Lỗi: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final svc = context.watch<AppState>().imouService;
    final matrix = ImouDoLynkService.getCapabilityMatrix(_selectedModelForMatrix);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionHeader(
          title: 'Imou / DoLynk Open Platform',
          subtitle: 'Quản lý thiết bị Imou qua open.imoulife.com API kết hợp LAN DHIP 37810',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _selectedHost,
                  decoration: const InputDecoration(labelText: 'Data Center (open.imoulife.com)'),
                  items: ImouDoLynkService.dataCenterHosts.entries
                      .map((e) => DropdownMenuItem(value: e.value, child: Text(e.key)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedHost = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _appIdCtrl,
                  decoration: const InputDecoration(labelText: 'App ID (Imou Console)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _appSecretCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'App Secret (Lưu mã hóa Keystore/Keychain)'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _loading ? null : _loginAndFetch,
                    icon: const Icon(Icons.cloud_done),
                    label: Text(_loading ? 'Đang kết nối...' : 'Đăng nhập & Lấy danh sách Imou'),
                  ),
                ),
                if (svc.accessToken != null && svc.accessToken!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Token active • Hết hạn: ${svc.tokenExpiry?.toLocal().toString().substring(0, 16) ?? "N/A"}',
                      style: const TextStyle(color: AppTheme.accentEmerald, fontSize: 12),
                    ),
                  ),
                if (_status.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_status, style: const TextStyle(color: AppTheme.accentCyan, fontSize: 12)),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        if (_cloudDevices.isNotEmpty) ...[
          SectionHeader(title: 'Thiết bị Cloud (${_cloudDevices.length})'),
          ..._cloudDevices.map(
            (d) => Card(
              child: ListTile(
                title: Text('${d.name} (${d.model})'),
                subtitle: Text('DeviceID: ${d.deviceId} • FW: ${d.firmware}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatusBadge(
                      label: d.isOnline ? 'Online' : 'Offline',
                      color: d.isOnline ? AppTheme.accentEmerald : AppTheme.accentRose,
                    ),
                    PopupMenuButton<String>(
                      onSelected: (act) async {
                        try {
                          if (act == 'reboot') await svc.restartDevice(d.deviceId);
                          if (act == 'flip') await svc.setFrameReverse(d.deviceId, '0', 'reverse');
                          if (act == 'ir_auto') await svc.setNightVisionMode(d.deviceId, '0', 'Intelligent');
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Đã gửi lệnh $act tới ${d.deviceId}')),
                            );
                          }
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Lỗi: $e')));
                          }
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'reboot', child: Text('Reboot thiết bị')),
                        PopupMenuItem(value: 'flip', child: Text('Lật hình (Frame Reverse)')),
                        PopupMenuItem(value: 'ir_auto', child: Text('Night Vision: Intelligent')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        const SectionHeader(
          title: 'Bảng Hỗ Trợ Tính Năng Theo Model (Supported / Not Supported)',
          subtitle: 'Phân tách rõ API Cloud vs cấu hình LAN DHIP/CGI/ONVIF',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _selectedModelForMatrix,
                  decoration: const InputDecoration(labelText: 'Chọn dòng Model Imou'),
                  items: const [
                    DropdownMenuItem(value: 'Ranger 2 (IPC-A22EP)', child: Text('Ranger 2 (IPC-A22EP) - PTZ')),
                    DropdownMenuItem(value: 'Cruiser SE+ (IPC-S21FA)', child: Text('Cruiser SE+ (IPC-S21FA) - PTZ')),
                    DropdownMenuItem(value: 'Bullet 2C (IPC-F22P)', child: Text('Bullet 2C (IPC-F22P) - Fixed')),
                    DropdownMenuItem(value: 'Cue 2 (IPC-C22EP)', child: Text('Cue 2 (IPC-C22EP) - Fixed')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _selectedModelForMatrix = v);
                  },
                ),
                const SizedBox(height: 10),
                ...matrix.map(
                  (row) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(row.feature, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(row.note, style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        StatusBadge(
                          label: row.cloudSupported ? 'Cloud: Yes' : 'Cloud: No',
                          color: row.cloudSupported ? AppTheme.accentEmerald : AppTheme.accentRose,
                        ),
                        StatusBadge(
                          label: row.lanSupported ? 'LAN: Yes' : 'LAN: No',
                          color: row.lanSupported ? AppTheme.accentCyan : AppTheme.textMuted,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
