import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models/camera_device.dart';
import '../../core/scanner/scan_engine.dart';
import '../../core/state/app_state.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class DashboardScreen extends StatelessWidget {
  final void Function(int navIndex) onNavigate;

  const DashboardScreen({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final onlineCount = state.devices.where((d) => d.isOnline).length;
    final uninitCount = state.devices.where((d) => !d.isInitialized).length;
    final authCount = state.devices.where((d) => d.authStatus == AuthStatus.authenticated).length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Hai nút nổi bật phía trên giao diện: SCAN ALL & SET PASS
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF102038), Color(0xFF141E30)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.accentCyan.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.radar_rounded, color: AppTheme.accentCyan, size: 22),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'TRUNG TÂM ĐIỀU KHIỂN CCTV',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  StatusBadge(
                    label: state.isScanning ? 'ĐANG QUÉT' : 'SẴN SÀNG',
                    color: state.isScanning ? AppTheme.accentAmber : AppTheme.accentEmerald,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: ElevatedButton.icon(
                      onPressed: state.isScanning
                          ? state.stopScan
                          : () => state.startScan(mode: ScanMode.scanAllBrands),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: state.isScanning ? AppTheme.accentRose : AppTheme.accentBlue,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      icon: Icon(state.isScanning ? Icons.stop_rounded : Icons.search_rounded),
                      label: Text(state.isScanning ? 'DỪNG QUÉT' : 'SCAN ALL'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: () => onNavigate(5), // SET PASS
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.accentCyan,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      icon: const Icon(Icons.vpn_key_rounded),
                      label: const Text('SET PASS'),
                    ),
                  ),
                ],
              ),
              if (state.isScanning) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: state.scanProgress.progress,
                  backgroundColor: AppTheme.bgDark,
                  color: AppTheme.accentCyan,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 6),
                Text(
                  '${state.scanProgress.phase} (${state.scanProgress.foundCount} thiết bị)',
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Thống kê tổng quan
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 600;
            final cards = [
              _StatCard(
                label: 'Tổng Camera',
                value: '${state.devices.length}',
                icon: Icons.videocam_rounded,
                color: AppTheme.accentCyan,
              ),
              _StatCard(
                label: 'Đang Online',
                value: '$onlineCount',
                icon: Icons.wifi_tethering_rounded,
                color: AppTheme.accentEmerald,
              ),
              _StatCard(
                label: 'Đã xác thực',
                value: '$authCount',
                icon: Icons.verified_user_rounded,
                color: AppTheme.accentBlue,
              ),
              _StatCard(
                label: 'Chưa kích hoạt',
                value: '$uninitCount',
                icon: Icons.warning_amber_rounded,
                color: AppTheme.accentAmber,
              ),
            ];
            return GridView.count(
              crossAxisCount: isWide ? 4 : 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: isWide ? 1.8 : 2.1,
              children: cards,
            );
          },
        ),
        const SizedBox(height: 18),

        const SectionHeader(
          title: 'Truy cập nhanh công cụ kỹ thuật',
          subtitle: 'Mở nhanh các module cấu hình & chẩn đoán',
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _QuickActionChip(icon: Icons.radar, label: 'Scan nâng cao', onTap: () => onNavigate(1)),
            _QuickActionChip(icon: Icons.lan_rounded, label: 'IP Manager', onTap: () => onNavigate(4)),
            _QuickActionChip(icon: Icons.security_rounded, label: 'Port Scanner', onTap: () => onNavigate(3)),
            _QuickActionChip(icon: Icons.cloud_sync_rounded, label: 'Imou / DoLynk', onTap: () => onNavigate(6)),
            _QuickActionChip(icon: Icons.settings_input_antenna, label: 'ONVIF', onTap: () => onNavigate(7)),
            _QuickActionChip(icon: Icons.play_circle_outline, label: 'RTSP Tools', onTap: () => onNavigate(8)),
            _QuickActionChip(icon: Icons.compare_arrows_rounded, label: 'Compare Scan', onTap: () => onNavigate(10)),
            _QuickActionChip(icon: Icons.layers_rounded, label: 'Batch Config', onTap: () => onNavigate(11)),
          ],
        ),
        const SizedBox(height: 20),

        SectionHeader(
          title: 'Thiết bị vừa phát hiện',
          subtitle: 'Hiển thị tối đa 6 thiết bị mới nhất',
          trailing: TextButton(
            onPressed: () => onNavigate(2),
            child: const Text('Xem tất cả'),
          ),
        ),
        if (state.devices.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  'Chưa có camera nào. Nhấn SCAN ALL để quét mạng LAN.',
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            ),
          )
        else
          ...state.devices.take(6).map(
                (d) => CameraDeviceTile(
                  device: d,
                  onTap: () => onNavigate(2),
                ),
              ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  label,
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickActionChip({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 16, color: AppTheme.accentCyan),
      label: Text(label),
      onPressed: onTap,
    );
  }
}
