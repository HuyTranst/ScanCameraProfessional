import 'package:flutter/material.dart';

import '../../core/models/camera_device.dart';
import '../../core/theme/app_theme.dart';

class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const StatusBadge({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const SectionHeader({super.key, required this.title, this.subtitle, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                  ),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class CameraDeviceTile extends StatelessWidget {
  final CameraDevice device;
  final VoidCallback? onTap;
  final Widget? trailing;

  const CameraDeviceTile({
    super.key,
    required this.device,
    this.onTap,
    this.trailing,
  });

  Color get _brandColor {
    switch (device.brand) {
      case CameraBrand.dahua:
      case CameraBrand.kbvision:
        return AppTheme.accentCyan;
      case CameraBrand.imou:
        return AppTheme.accentAmber;
      case CameraBrand.hikvision:
      case CameraBrand.ezviz:
        return AppTheme.accentRose;
      default:
        return AppTheme.accentBlue;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _brandColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _brandColor.withValues(alpha: 0.4)),
                ),
                child: Icon(Icons.videocam_rounded, color: _brandColor, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          device.ip,
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusBadge(
                          label: device.brand.displayName,
                          color: _brandColor,
                        ),
                        const SizedBox(width: 6),
                        StatusBadge(
                          label: device.isOnline ? 'Online' : 'Offline',
                          color: device.isOnline ? AppTheme.accentEmerald : AppTheme.accentRose,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${device.model.isEmpty ? "IPC" : device.model} • MAC: ${device.mac.isEmpty ? "N/A" : device.mac}',
                      style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      children: [
                        Text(
                          'HTTP:${device.httpPort}  RTSP:${device.rtspPort}  SDK:${device.sdkPort}',
                          style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                        ),
                        if (device.serial.isNotEmpty)
                          Text(
                            'SN:${device.serial}',
                            style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                          ),
                        if (!device.isInitialized)
                          const Text(
                            'CHƯA KÍCH HOẠT',
                            style: TextStyle(
                              color: AppTheme.accentAmber,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}
