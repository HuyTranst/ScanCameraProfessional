import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/models/scan_history.dart';
import '../../core/services/report_export_service.dart';
import '../../core/services/scan_compare_service.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class ScanHistoryScreen extends StatelessWidget {
  const ScanHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final fmt = DateFormat('dd/MM/yyyy HH:mm');

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionHeader(
          title: 'Scan History',
          subtitle: 'Lưu toàn bộ các phiên quét mạng LAN phục vụ tra cứu và so sánh',
        ),
        if (state.scanHistory.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text('Chưa có lịch sử quét nào.', style: TextStyle(color: AppTheme.textSecondary)),
              ),
            ),
          )
        else
          ...state.scanHistory.map(
            (s) => Card(
              child: ListTile(
                leading: const Icon(Icons.history, color: AppTheme.accentCyan),
                title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${fmt.format(s.startedAt)} • Subnet: ${s.subnet} • ${s.deviceCount} thiết bị'),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, color: AppTheme.accentRose),
                  onPressed: () async {
                    await state.db.deleteScanSession(s.id);
                    await state.refreshAllData();
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class CompareScanScreen extends StatefulWidget {
  const CompareScanScreen({super.key});

  @override
  State<CompareScanScreen> createState() => _CompareScanScreenState();
}

class _CompareScanScreenState extends State<CompareScanScreen> {
  ScanSession? _baseline;
  ScanSession? _target;
  ScanComparisonResult? _result;

  void _runCompare() {
    if (_baseline == null || _target == null) return;
    setState(() {
      _result = ScanCompareService.compare(_baseline!, _target!);
    });
  }

  Color _diffColor(DiffChangeType type) {
    switch (type) {
      case DiffChangeType.added:
        return AppTheme.accentEmerald;
      case DiffChangeType.removed:
        return AppTheme.accentRose;
      case DiffChangeType.ipChanged:
      case DiffChangeType.portChanged:
        return AppTheme.accentCyan;
      default:
        return AppTheme.accentAmber;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessions = context.watch<AppState>().scanHistory;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionHeader(
          title: 'Compare Scan (Before / After)',
          subtitle: 'Nhận diện Camera mới, Biến mất, Đổi IP, Đổi MAC, Đổi Port, Đổi Firmware',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                DropdownButtonFormField<ScanSession>(
                  initialValue: sessions.contains(_baseline) ? _baseline : null,
                  decoration: const InputDecoration(labelText: 'Phiên gốc (Before)'),
                  items: sessions.map((s) => DropdownMenuItem(value: s, child: Text(s.name))).toList(),
                  onChanged: (v) => setState(() => _baseline = v),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<ScanSession>(
                  initialValue: sessions.contains(_target) ? _target : null,
                  decoration: const InputDecoration(labelText: 'Phiên mới (After)'),
                  items: sessions.map((s) => DropdownMenuItem(value: s, child: Text(s.name))).toList(),
                  onChanged: (v) => setState(() => _target = v),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: (_baseline != null && _target != null) ? _runCompare : null,
                        icon: const Icon(Icons.compare_arrows),
                        label: const Text('SO SÁNH NGAY'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: _result == null
                          ? null
                          : () async {
                              final file = await ReportExportService.exportDevicesPdf(
                                _target!.devices,
                                comparison: _result,
                              );
                              await Share.shareXFiles([XFile(file.path)], text: 'Compare Scan PDF');
                            },
                      icon: const Icon(Icons.picture_as_pdf),
                      label: const Text('Xuất PDF'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_result != null) ...[
          const SizedBox(height: 14),
          SectionHeader(
            title: 'Thay đổi phát hiện (${_result!.changes.length})',
            subtitle: 'Không đổi: ${_result!.unchangedCount} thiết bị',
          ),
          if (_result!.changes.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: Text('Không có sự thay đổi nào giữa 2 phiên quét.')),
              ),
            )
          else
            ..._result!.changes.map(
              (c) => Card(
                child: ListTile(
                  leading: StatusBadge(label: c.type.label, color: _diffColor(c.type)),
                  title: Text(c.after?.ip ?? c.before?.ip ?? ''),
                  subtitle: Text(c.detail),
                ),
              ),
            ),
        ],
      ],
    );
  }
}
