# Báo Cáo Kiểm Thử – Scan Camera Professional

## 1. Kiểm thử tự động (Unit Test & Widget Test)
Môi trường: Windows 11, Flutter 3.50.4 (Dart 3.14.4).
Lệnh chạy: `flutter analyze --no-fatal-infos` và `flutter test`.

| Hạng mục kiểm thử | Loại kiểm thử | Kết quả |
|---|---|---|
| `DahuaDhipDriver.buildSearchPacket` & `parseResponse` (`Init` bitmask, phân loại Imou/Dahua) | Unit Test (Mô phỏng gói tin DHIP) | PASS |
| `HikvisionSadpDriver.parseSadpXml` | Unit Test (Mô phỏng XML SADP) | PASS |
| `OnvifDriver.parseProbeMatch` | Unit Test (Mô phỏng XML WS-Discovery) | PASS |
| `RtspDriver.generateRtspUrl` (Dahua & Hikvision) | Unit Test | PASS |
| `CameraConfigService.incrementIp`, `ScanEngine.parseIpTargets`, `PortScanner.parsePortSpec` | Unit Test | PASS |
| `ScanCompareService.compare` (Added, Removed, IP Changed theo Serial) | Unit Test | PASS |
| `NetworkToolsService.calculateSubnet`, `OuiDatabase.lookupBrand`, `CryptoVault.generateStrongPassword` | Unit Test | PASS |
| `ScanCameraProApp` Dashboard render (`SCAN ALL`, `SET PASS`) | Widget Test | PASS |

Tổng kết tự động: **9/9 tests PASS**, `0` lỗi biên dịch.

## 2. Kiểm thử thực tế trên thiết bị thật (Camera LAN & Imou Cloud)
Do môi trường build hiện tại là máy trạm phát triển không kết nối trực tiếp tới camera vật lý (Dahua, Hikvision, Imou, ONVIF) và không có tài khoản developer Imou Console kèm thiết bị thật đang online:
- Các tính năng giao tiếp phần cứng thật (Scan UDP LAN thực tế, Test Login camera thật, Đổi IP/Port/Mật khẩu/Reboot camera thật, DoLynk API live call, cài đặt APK trên điện thoại Android thật, cài đặt IPA trên iPhone TrollStore thật) **CHƯA ĐƯỢC KIỂM THỬ TRÊN PHẦN CỨNG THẬT** trong phiên làm việc này.
- Người dùng cần cài đặt `ScanCameraProfessional.apk` lên điện thoại Android trong cùng mạng LAN camera để nghiệm thu thực tế trên thiết bị thật.
