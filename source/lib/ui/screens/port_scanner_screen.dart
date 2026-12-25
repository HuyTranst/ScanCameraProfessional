import 'dart:io';

import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/scanner/port_scanner.dart';
import '../../core/scanner/scan_engine.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class PortScannerScreen extends StatefulWidget {
  const PortScannerScreen({super.key});

  @override
  State<PortScannerScreen> createState() => _PortScannerScreenState();
}

class _PortScannerScreenState extends State<PortScannerScreen> {
  final TextEditingController _ipsCtrl = TextEditingController(text: '192.168.1.1');
  final TextEditingController _portsCtrl =
      TextEditingController(text: '21,22,23,53,80,443,554,1900,3702,8000,8080,8554,8899,34567,37777');
  final PortScanner _scanner = PortScanner();

  bool _scanning = false;
  double _progress = 0;
  List<PortScanResult> _results = [];

  @override
  void dispose() {
    _ipsCtrl.dispose();
    _portsCtrl.dispose();
    super.dispose();
  }

  Future<void> _runScan() async {
    final ips = ScanEngine.parseIpTargets(_ipsCtrl.text);
    final ports = PortScanner.parsePortSpec(_portsCtrl.text);
    if (ips.isEmpty || ports.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng nhập IP và Port hợp lệ')),
      );
      return;
    }

    setState(() {
      _scanning = true;
      _progress = 0;
      _results = [];
    });

    final all = <PortScanResult>[];
    for (int i = 0; i < ips.length; i++) {
      final res = await _scanner.scanIpPorts(
        ip: ips[i],
        ports: ports,
        onProgress: (prog, _) {
          if (mounted) {
            setState(() => _progress = (i + prog) / ips.length);
          }
        },
      );
      all.addAll(res);
    }

    if (mounted) {
      setState(() {
        _scanning = false;
        _results = all;
      });
    }
  }

  Future<void> _exportCsv() async {
    if (_results.isEmpty) return;
    final rows = [
      ['IP', 'Port', 'State', 'Service', 'RTT (ms)', 'Device Category'],
      ..._results.map((r) => [
            r.ip,
            r.port,
            r.state.name.toUpperCase(),
            r.serviceName,
            r.responseTimeMs,
            r.deviceCategory,
          ]),
    ];
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'port_scan_${DateTime.now().millisecondsSinceEpoch}.csv'));
    await file.writeAsString(const ListToCsvConverter().convert(rows));
    await Share.shareXFiles([XFile(file.path)], text: 'Port Scan Report');
  }

  @override
  Widget build(BuildContext context) {
    final openOnly = _results.where((r) => r.state == PortState.open).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionHeader(
          title: 'Port Scanner (1–65535)',
          subtitle: 'Quét TCP Port nhiều IP, nhận diện dịch vụ CCTV & phân loại Camera / Router / Firewall',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                TextField(
                  controller: _ipsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Danh sách IP (vd: 192.168.1.1, 192.168.1.10-20)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _portsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Port cần quét (vd: 80,554,8000,37777 hoặc 1-1024)',
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    ActionChip(
                      label: const Text('CCTV Ports'),
                      onPressed: () => _portsCtrl.text = '80,443,554,3702,8000,8080,8554,8899,34567,37777',
                    ),
                    ActionChip(
                      label: const Text('Top 1–1024'),
                      onPressed: () => _portsCtrl.text = '1-1024',
                    ),
                    ActionChip(
                      label: const Text('Full 1–65535'),
                      onPressed: () => _portsCtrl.text = '1-65535',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _scanning ? null : _runScan,
                        icon: const Icon(Icons.radar),
                        label: Text(_scanning ? 'Đang quét...' : 'QUÉT PORT'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: _results.isEmpty ? null : _exportCsv,
                      icon: const Icon(Icons.download),
                      label: const Text('Export CSV'),
                    ),
                  ],
                ),
                if (_scanning) ...[
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: _progress, color: AppTheme.accentCyan),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        SectionHeader(
          title: 'Port đang mở (${openOnly.length} / ${_results.length})',
          subtitle: openOnly.isNotEmpty
              ? 'Phân loại thiết bị: ${openOnly.first.deviceCategory}'
              : 'Chưa có port mở hoặc chưa chạy quét',
        ),
        ..._results.where((r) => r.state == PortState.open || _results.length <= 40).map(
              (r) => Card(
                child: ListTile(
                  leading: Icon(
                    r.state == PortState.open ? Icons.lock_open_rounded : Icons.shield_outlined,
                    color: r.state == PortState.open
                        ? AppTheme.accentEmerald
                        : (r.state == PortState.closed ? AppTheme.accentRose : AppTheme.accentAmber),
                  ),
                  title: Text('${r.ip}:${r.port} — ${r.serviceName}'),
                  subtitle: Text('${r.deviceCategory} • RTT: ${r.responseTimeMs}ms'),
                  trailing: StatusBadge(
                    label: r.state.name.toUpperCase(),
                    color: r.state == PortState.open
                        ? AppTheme.accentEmerald
                        : (r.state == PortState.closed ? AppTheme.accentRose : AppTheme.accentAmber),
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
