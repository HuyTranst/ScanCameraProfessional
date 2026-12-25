import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/camera_device.dart';
import '../../core/scanner/scan_engine.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class ScanCameraScreen extends StatefulWidget {
  const ScanCameraScreen({super.key});

  @override
  State<ScanCameraScreen> createState() => _ScanCameraScreenState();
}

class _ScanCameraScreenState extends State<ScanCameraScreen> {
  ScanMode _mode = ScanMode.scanAllBrands;
  CameraBrand _selectedBrand = CameraBrand.dahua;
  final TextEditingController _customRangeCtrl = TextEditingController(text: '192.168.1.1-192.168.1.254');
  final TextEditingController _multiSubnetCtrl = TextEditingController(text: '192.168.1.0/24\n192.168.2.0/24');
  List<String> _importedIps = [];

  @override
  void dispose() {
    _customRangeCtrl.dispose();
    _multiSubnetCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickIpFile() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['txt', 'csv'],
    );
    if (res == null || res.files.single.path == null) return;
    final content = await File(res.files.single.path!).readAsString();
    final ips = ScanEngine.parseIpTargets(content);
    setState(() => _importedIps = ips);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã import ${ips.length} địa chỉ IP từ file')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionHeader(
          title: 'Scan Camera Đa Hãng',
          subtitle: 'DHIP 37810 • SADP 37020 • ONVIF 3702 • SSDP 1900 • TCP/HTTP/RTSP',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Chế độ quét:', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ScanMode.values.map((m) {
                    return ChoiceChip(
                      label: Text(m.label),
                      selected: _mode == m,
                      onSelected: (_) => setState(() => _mode = m),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),

                if (_mode == ScanMode.scanByBrand) ...[
                  DropdownButtonFormField<CameraBrand>(
                    initialValue: _selectedBrand,
                    decoration: const InputDecoration(labelText: 'Chọn hãng Camera'),
                    items: CameraBrand.values
                        .where((b) => b != CameraBrand.unknown)
                        .map((b) => DropdownMenuItem(value: b, child: Text(b.displayName)))
                        .toList(),
                    onChanged: (v) {
                      if (v != null) setState(() => _selectedBrand = v);
                    },
                  ),
                ],

                if (_mode == ScanMode.scanCustomRange) ...[
                  TextField(
                    controller: _customRangeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Dải IP tùy chỉnh (vd: 192.168.1.1-254 hoặc 192.168.1.0/24)',
                    ),
                  ),
                ],

                if (_mode == ScanMode.scanMultiSubnet) ...[
                  TextField(
                    controller: _multiSubnetCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Nhiều Subnet (mỗi dòng 1 subnet CIDR hoặc dải IP)',
                    ),
                  ),
                ],

                if (_mode == ScanMode.importList) ...[
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: _pickIpFile,
                        icon: const Icon(Icons.upload_file),
                        label: const Text('Chọn file TXT / CSV'),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${_importedIps.length} IP sẵn sàng',
                        style: const TextStyle(color: AppTheme.accentCyan),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: state.isScanning
                        ? state.stopScan
                        : () {
                            List<String> custom = [];
                            List<String> subnets = [];
                            if (_mode == ScanMode.scanCustomRange) {
                              custom = ScanEngine.parseIpTargets(_customRangeCtrl.text);
                            } else if (_mode == ScanMode.importList) {
                              custom = _importedIps;
                            } else if (_mode == ScanMode.scanMultiSubnet) {
                              subnets = _multiSubnetCtrl.text
                                  .split('\n')
                                  .map((e) => e.trim())
                                  .where((e) => e.isNotEmpty)
                                  .toList();
                            }
                            state.startScan(
                              mode: _mode,
                              targetBrand: _selectedBrand,
                              customTargets: custom,
                              multiSubnets: subnets,
                            );
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: state.isScanning ? AppTheme.accentRose : AppTheme.accentBlue,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: Icon(state.isScanning ? Icons.stop : Icons.radar),
                    label: Text(state.isScanning ? 'DỪNG QUÉT' : 'BẮT ĐẦU QUÉT'),
                  ),
                ),

                if (state.isScanning || state.scanProgress.progress > 0) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(
                    value: state.scanProgress.progress,
                    backgroundColor: AppTheme.bgDark,
                    color: AppTheme.accentCyan,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${state.scanProgress.phase} — Tìm thấy: ${state.devices.length} thiết bị',
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        SectionHeader(
          title: 'Kết quả quét (${state.devices.length})',
          subtitle: 'Cập nhật theo thời gian thực khi nhận phản hồi UDP/TCP',
        ),
        ...state.devices.map((d) => CameraDeviceTile(device: d)),
      ],
    );
  }
}
