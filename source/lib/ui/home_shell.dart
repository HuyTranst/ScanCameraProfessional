import 'package:flutter/material.dart';

import '../core/theme/app_theme.dart';
import 'screens/all_devices_screen.dart';
import 'screens/batch_config_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/history_compare_screens.dart';
import 'screens/imou_dolynk_screen.dart';
import 'screens/ip_manager_screen.dart';
import 'screens/network_tools_screen.dart';
import 'screens/onvif_rtsp_screens.dart';
import 'screens/port_scanner_screen.dart';
import 'screens/reports_settings_screens.dart';
import 'screens/scan_camera_screen.dart';
import 'screens/set_pass_screen.dart';

class _NavItem {
  final String title;
  final IconData icon;
  const _NavItem(this.title, this.icon);
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  static const List<_NavItem> _navItems = [
    _NavItem('Dashboard', Icons.dashboard_rounded),
    _NavItem('Scan Camera', Icons.radar_rounded),
    _NavItem('All Devices', Icons.videocam_rounded),
    _NavItem('Port Scanner', Icons.security_rounded),
    _NavItem('IP Manager', Icons.lan_rounded),
    _NavItem('SET PASS', Icons.vpn_key_rounded),
    _NavItem('Imou / DoLynk', Icons.cloud_sync_rounded),
    _NavItem('ONVIF Manager', Icons.settings_input_antenna_rounded),
    _NavItem('RTSP Tools', Icons.play_circle_outline_rounded),
    _NavItem('Scan History', Icons.history_rounded),
    _NavItem('Compare Scan', Icons.compare_arrows_rounded),
    _NavItem('Batch Configuration', Icons.layers_rounded),
    _NavItem('Network Tools', Icons.build_circle_outlined),
    _NavItem('Reports', Icons.assessment_rounded),
    _NavItem('Settings', Icons.settings_rounded),
  ];

  void _navigateTo(int index) {
    setState(() => _selectedIndex = index);
  }

  Widget _buildBody() {
    switch (_selectedIndex) {
      case 0:
        return DashboardScreen(onNavigate: _navigateTo);
      case 1:
        return const ScanCameraScreen();
      case 2:
        return const AllDevicesScreen();
      case 3:
        return const PortScannerScreen();
      case 4:
        return const IpManagerScreen();
      case 5:
        return const SetPassScreen();
      case 6:
        return const ImouDoLynkScreen();
      case 7:
        return const OnvifManagerScreen();
      case 8:
        return const RtspToolsScreen();
      case 9:
        return const ScanHistoryScreen();
      case 10:
        return const CompareScanScreen();
      case 11:
        return const BatchConfigScreen();
      case 12:
        return const NetworkToolsScreen();
      case 13:
        return const ReportsScreen();
      case 14:
        return SettingsScreen(onOpenPasswordManager: () => _navigateTo(5));
      default:
        return DashboardScreen(onNavigate: _navigateTo);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.of(context).size.width >= 840;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Icon(Icons.camera_indoor_rounded, color: AppTheme.accentCyan, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'SCAN CAMERA PRO • ${_navItems[_selectedIndex].title}',
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: [
          if (_selectedIndex != 5)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: TextButton.icon(
                onPressed: () => _navigateTo(5),
                style: TextButton.styleFrom(
                  backgroundColor: AppTheme.accentCyan.withValues(alpha: 0.16),
                  foregroundColor: AppTheme.accentCyan,
                ),
                icon: const Icon(Icons.vpn_key_rounded, size: 16),
                label: const Text('SET PASS', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
        ],
      ),
      drawer: isTablet
          ? null
          : Drawer(
              backgroundColor: AppTheme.bgCard,
              child: SafeArea(
                child: Column(
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: const BoxDecoration(
                        border: Border(bottom: BorderSide(color: AppTheme.borderSubtle)),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SCAN CAMERA PRO',
                            style: TextStyle(
                              color: AppTheme.accentCyan,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Multi-Brand CCTV Tool',
                            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _navItems.length,
                        itemBuilder: (_, i) {
                          final item = _navItems[i];
                          final selected = i == _selectedIndex;
                          return ListTile(
                            selected: selected,
                            selectedTileColor: AppTheme.accentCyan.withValues(alpha: 0.14),
                            leading: Icon(
                              item.icon,
                              color: selected ? AppTheme.accentCyan : AppTheme.textSecondary,
                            ),
                            title: Text(
                              '${i + 1}. ${item.title}',
                              style: TextStyle(
                                color: selected ? AppTheme.accentCyan : AppTheme.textPrimary,
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                fontSize: 14,
                              ),
                            ),
                            onTap: () {
                              _navigateTo(i);
                              Navigator.pop(context);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: Row(
        children: [
          if (isTablet)
            Container(
              width: 230,
              decoration: const BoxDecoration(
                color: AppTheme.bgCard,
                border: Border(right: BorderSide(color: AppTheme.borderSubtle)),
              ),
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: _navItems.length,
                itemBuilder: (_, i) {
                  final item = _navItems[i];
                  final selected = i == _selectedIndex;
                  return ListTile(
                    dense: true,
                    selected: selected,
                    selectedTileColor: AppTheme.accentCyan.withValues(alpha: 0.15),
                    leading: Icon(
                      item.icon,
                      size: 20,
                      color: selected ? AppTheme.accentCyan : AppTheme.textSecondary,
                    ),
                    title: Text(
                      item.title,
                      style: TextStyle(
                        color: selected ? AppTheme.accentCyan : AppTheme.textPrimary,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        fontSize: 13,
                      ),
                    ),
                    onTap: () => _navigateTo(i),
                  );
                },
              ),
            ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: KeyedSubtree(
                key: ValueKey(_selectedIndex),
                child: _buildBody(),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
