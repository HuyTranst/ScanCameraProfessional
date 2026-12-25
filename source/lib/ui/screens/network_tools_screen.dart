import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/network/oui_database.dart';
import '../../core/services/network_tools_service.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class NetworkToolsScreen extends StatefulWidget {
  const NetworkToolsScreen({super.key});

  @override
  State<NetworkToolsScreen> createState() => _NetworkToolsScreenState();
}

class _NetworkToolsScreenState extends State<NetworkToolsScreen> {
  final NetworkToolsService _tools = NetworkToolsService();
  final TextEditingController _hostCtrl = TextEditingController(text: '192.168.1.1');
  final TextEditingController _macCtrl = TextEditingController(text: 'A8:31:62:D7:B2:7A');
  final TextEditingController _subnetIpCtrl = TextEditingController(text: '192.168.1.100');
  final TextEditingController _cidrCtrl = TextEditingController(text: '24');
  final TextEditingController _qrCtrl = TextEditingController(text: 'rtsp://admin@192.168.1.108:554/cam/realmonitor?channel=1&subtype=0');

  String _pingOutput = '';
  String _macVendor = '';
  SubnetCalculation? _subnetResult;

  @override
  void dispose() {
    _hostCtrl.dispose();
    _macCtrl.dispose();
    _subnetIpCtrl.dispose();
    _cidrCtrl.dispose();
    _qrCtrl.dispose();
    super.dispose();
  }

  Future<void> _runLatencyTest() async {
    final host = _hostCtrl.text.trim();
    final samples = <LatencySample>[];
    for (int i = 1; i <= 4; i++) {
      samples.add(await _tools.pingTcpHost(host, port: 80, seq: i));
      if (mounted) {
        final loss = samples.where((s) => !s.success).length * 100 ~/ samples.length;
        setState(() {
          _pingOutput = '${samples.map((s) => s.message).join('\n')}\nPacket Loss: $loss%';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final devices = context.watch<AppState>().devices;
    final duplicates = NetworkToolsService.detectDuplicateIps(devices);
    final auditIssues = NetworkToolsService.runSecurityAudit(devices);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionHeader(
          title: 'Network Tools & Diagnostics',
          subtitle: 'Ping/Latency • DNS • MAC Lookup • Subnet Calculator • Security Audit • QR Code',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Ping / TCP Latency & DNS Lookup', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                TextField(controller: _hostCtrl, decoration: const InputDecoration(labelText: 'IP hoặc Domain')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    ElevatedButton(onPressed: _runLatencyTest, child: const Text('Ping / Latency (4x)')),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      onPressed: () async {
                        try {
                          final ips = await _tools.dnsLookup(_hostCtrl.text);
                          setState(() => _pingOutput = 'DNS: ${ips.join(', ')}');
                        } catch (e) {
                          setState(() => _pingOutput = 'DNS Error: $e');
                        }
                      },
                      child: const Text('DNS Lookup'),
                    ),
                  ],
                ),
                if (_pingOutput.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(_pingOutput, style: const TextStyle(color: AppTheme.accentCyan, fontSize: 12)),
                ],
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('MAC / OUI Lookup & IP Subnet Calculator', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: TextField(controller: _macCtrl, decoration: const InputDecoration(labelText: 'MAC Address'))),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () => setState(() => _macVendor = OuiDatabase.lookupVendorName(_macCtrl.text)),
                      child: const Text('Tra cứu'),
                    ),
                  ],
                ),
                if (_macVendor.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Hãng OUI: $_macVendor', style: const TextStyle(color: AppTheme.accentEmerald)),
                  ),
                const Divider(height: 20),
                Row(
                  children: [
                    Expanded(flex: 3, child: TextField(controller: _subnetIpCtrl, decoration: const InputDecoration(labelText: 'IP'))),
                    const SizedBox(width: 8),
                    Expanded(child: TextField(controller: _cidrCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'CIDR'))),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _subnetResult = NetworkToolsService.calculateSubnet(
                            _subnetIpCtrl.text,
                            int.tryParse(_cidrCtrl.text) ?? 24,
                          );
                        });
                      },
                      child: const Text('Tính'),
                    ),
                  ],
                ),
                if (_subnetResult != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Network: ${_subnetResult!.networkAddress} | Mask: ${_subnetResult!.subnetMask}\n'
                    'Broadcast: ${_subnetResult!.broadcastAddress} | Hosts: ${_subnetResult!.firstHost} - ${_subnetResult!.lastHost} (${_subnetResult!.usableHosts})',
                    style: const TextStyle(fontSize: 12, color: AppTheme.accentCyan),
                  ),
                ],
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Security Audit (${auditIssues.length} cảnh báo) • Trùng IP (${duplicates.length})',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (auditIssues.isEmpty)
                  const Text('Chưa phát hiện rủi ro bảo mật.', style: TextStyle(color: AppTheme.accentEmerald))
                else
                  ...auditIssues.take(8).map(
                        (i) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: StatusBadge(
                            label: i.severity,
                            color: i.severity == 'HIGH' ? AppTheme.accentRose : AppTheme.accentAmber,
                          ),
                          title: Text(i.title, style: const TextStyle(fontSize: 12)),
                          subtitle: Text(i.recommendation, style: const TextStyle(fontSize: 11)),
                        ),
                      ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                const Text('Tạo mã QR cấu hình / RTSP', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                TextField(
                  controller: _qrCtrl,
                  decoration: const InputDecoration(labelText: 'Nội dung QR'),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(8),
                  color: Colors.white,
                  child: QrImageView(data: _qrCtrl.text, size: 150),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
