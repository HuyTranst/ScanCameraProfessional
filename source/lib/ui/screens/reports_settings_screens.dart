import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../core/models/project_model.dart';
import '../../core/services/report_export_service.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionHeader(
          title: 'Reports — Xuất Báo Cáo Kỹ Thuật',
          subtitle: 'Hỗ trợ CSV, Excel (.xlsx), PDF (.pdf). Bảo mật: Tuyệt đối không xuất mật khẩu.',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Số thiết bị trong dự án hiện tại: ${state.devices.length}'),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ElevatedButton.icon(
                      onPressed: state.devices.isEmpty
                          ? null
                          : () async {
                              final f = await ReportExportService.exportDevicesCsv(state.devices);
                              await Share.shareXFiles([XFile(f.path)], text: 'Scan Camera CSV Report');
                            },
                      icon: const Icon(Icons.table_chart),
                      label: const Text('Xuất CSV'),
                    ),
                    ElevatedButton.icon(
                      onPressed: state.devices.isEmpty
                          ? null
                          : () async {
                              final f = await ReportExportService.exportDevicesExcel(state.devices);
                              await Share.shareXFiles([XFile(f.path)], text: 'Scan Camera Excel Report');
                            },
                      icon: const Icon(Icons.grid_on),
                      label: const Text('Xuất Excel (.xlsx)'),
                    ),
                    ElevatedButton.icon(
                      onPressed: state.devices.isEmpty
                          ? null
                          : () async {
                              final f = await ReportExportService.exportDevicesPdf(state.devices);
                              await Share.shareXFiles([XFile(f.path)], text: 'Scan Camera PDF Report');
                            },
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentCyan, foregroundColor: Colors.black),
                      icon: const Icon(Icons.picture_as_pdf),
                      label: const Text('Xuất PDF'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class SettingsScreen extends StatelessWidget {
  final VoidCallback onOpenPasswordManager;

  const SettingsScreen({super.key, required this.onOpenPasswordManager});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionHeader(
          title: 'Settings & Multi-Project',
          subtitle: 'Quản lý dự án, bảo mật Password Manager, Backup / Restore SQLite',
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.vpn_key, color: AppTheme.accentCyan),
            title: const Text('Default Password Manager'),
            subtitle: const Text('Quản lý tài khoản mặc định theo Hãng / Model / Camera'),
            trailing: const Icon(Icons.chevron_right),
            onTap: onOpenPasswordManager,
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Dự án (Multi-Project)', style: TextStyle(fontWeight: FontWeight.w700)),
                    TextButton.icon(
                      onPressed: () {
                        final nameCtrl = TextEditingController();
                        showDialog(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: AppTheme.bgCard,
                            title: const Text('Tạo dự án mới'),
                            content: TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Tên công trình / dự án')),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
                              ElevatedButton(
                                onPressed: () async {
                                  if (nameCtrl.text.trim().isEmpty) return;
                                  await state.createProject(ProjectModel(
                                    id: const Uuid().v4(),
                                    name: nameCtrl.text.trim(),
                                    createdAt: DateTime.now(),
                                  ));
                                  if (ctx.mounted) Navigator.pop(ctx);
                                },
                                child: const Text('Tạo'),
                              ),
                            ],
                          ),
                        );
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('Dự án mới'),
                    ),
                  ],
                ),
                DropdownButtonFormField<String>(
                  initialValue: state.activeProjectId,
                  items: state.projects
                      .map((proj) => DropdownMenuItem(value: proj.id, child: Text(proj.name)))
                      .toList(),
                  onChanged: (id) {
                    if (id != null) state.switchProject(id);
                  },
                ),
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
                const Text('Backup & Restore Cơ sở dữ liệu', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final jsonStr = await state.db.exportBackupJson();
                          final dir = await getApplicationDocumentsDirectory();
                          final f = File(p.join(dir.path, 'scancamera_backup.json'));
                          await f.writeAsString(jsonStr);
                          await Share.shareXFiles([XFile(f.path)], text: 'Scan Camera Pro Backup');
                        },
                        icon: const Icon(Icons.backup),
                        label: const Text('Backup DB'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
                          if (res == null || res.files.single.path == null) return;
                          final str = await File(res.files.single.path!).readAsString();
                          final count = await state.db.restoreBackupJson(str);
                          await state.refreshAllData();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Đã khôi phục $count bản ghi')),
                            );
                          }
                        },
                        icon: const Icon(Icons.restore),
                        label: const Text('Restore DB'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
