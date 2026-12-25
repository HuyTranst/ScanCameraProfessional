import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/camera_device.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class AllDevicesScreen extends StatefulWidget {
  const AllDevicesScreen({super.key});

  @override
  State<AllDevicesScreen> createState() => _AllDevicesScreenState();
}

class _AllDevicesScreenState extends State<AllDevicesScreen> {
  String _search = '';
  CameraBrand? _brandFilter;

  void _showDeviceDetail(BuildContext context, CameraDevice device) {
    final state = context.read<AppState>();
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bgCard,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.videocam_rounded, color: AppTheme.accentCyan),
                const SizedBox(width: 8),
                Text(
                  '${device.ip} (${device.brand.displayName})',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const Divider(),
            _InfoRow('Model', device.model),
            _InfoRow('Serial', device.serial),
            _InfoRow('Device ID', device.deviceId),
            _InfoRow('MAC', device.mac),
            _InfoRow('Firmware', device.firmware),
            _InfoRow('Ports', 'HTTP:${device.httpPort}  HTTPS:${device.httpsPort}  RTSP:${device.rtspPort}  ONVIF:${device.onvifPort}  SDK:${device.sdkPort}'),
            _InfoRow('Network', '${device.isDhcp ? "DHCP" : "Static"} | Mask: ${device.subnet} | GW: ${device.gateway}'),
            _InfoRow('Trạng thái Auth', device.authStatus.label),
            _InfoRow('Nguồn quét', '${device.discoverySource} (${device.responseTimeMs}ms)'),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: () async {
                    Navigator.pop(ctx);
                    final res = await state.configService.authenticateFromVault(device);
                    await state.refreshAllData();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(res.message)),
                      );
                    }
                  },
                  icon: const Icon(Icons.verified_user),
                  label: const Text('TEST LOGIN (Vault)'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final creds = await state.db.resolveCredentialsForDevice(device);
                    if (creds.isEmpty) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Chưa có tài khoản trong SET PASS')),
                        );
                      }
                      return;
                    }
                    final res = await state.configService.rebootDevice(
                      device: device,
                      username: creds.first.username,
                      password: creds.first.password,
                    );
                    if (context.mounted) {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(res.$2)),
                      );
                    }
                  },
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Reboot'),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final filtered = state.devices.where((d) {
      if (_brandFilter != null && d.brand != _brandFilter) return false;
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return d.ip.toLowerCase().contains(q) ||
          d.mac.toLowerCase().contains(q) ||
          d.serial.toLowerCase().contains(q) ||
          d.model.toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    hintText: 'Tìm theo IP, MAC, Serial, Model...',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              const SizedBox(width: 10),
              DropdownButton<CameraBrand?>(
                value: _brandFilter,
                dropdownColor: AppTheme.bgElevated,
                hint: const Text('Tất cả hãng'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Tất cả hãng')),
                  ...CameraBrand.values
                      .where((b) => b != CameraBrand.unknown)
                      .map((b) => DropdownMenuItem(value: b, child: Text(b.displayName))),
                ],
                onChanged: (v) => setState(() => _brandFilter = v),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Text(
                    'Không có thiết bị phù hợp.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  itemCount: filtered.length,
                  itemBuilder: (_, i) => CameraDeviceTile(
                    device: filtered[i],
                    onTap: () => _showDeviceDetail(context, filtered[i]),
                  ),
                ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
          ),
          Expanded(
            child: Text(
              value.isEmpty ? 'N/A' : value,
              style: const TextStyle(color: AppTheme.textPrimary, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
