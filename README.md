# SCAN CAMERA PROFESSIONAL

Phần mềm chuyên nghiệp dành cho kỹ thuật viên CCTV: Quét, nhận diện, quản lý, cấu hình và bảo trì camera IP đa hãng trên **Android (APK)** và **iOS TrollStore (IPA)**.

## Tính năng chính
1. **Dashboard**: Nút **SCAN ALL** & **SET PASS** nổi bật, thống kê trực quan Online/Offline, đã xác thực, chưa kích hoạt.
2. **Scan Camera Đa Hãng**: Hỗ trợ Dahua, Hikvision, Imou, KBVision, Ezviz, TP-Link VIGI, Axis, Uniview, Tiandy, Reolink, Vivotek, Bosch, Panasonic, Hanwha, Provision-ISR và ONVIF qua DHIP (UDP 37810), SADP (UDP 37020), ONVIF WS-Discovery (UDP 3702), SSDP (UDP 1900), TCP Connect + HTTP/RTSP Banner + MAC/OUI.
3. **SET PASS (Default Password Manager)**: Lưu tài khoản mã hóa AES-256 trên Android Keystore / iOS Keychain, khóa sinh trắc học, thứ tự ưu tiên: Camera riêng → Model → Hãng, TEST LOGIN giới hạn retry tránh khóa camera, đổi mật khẩu đơn/hàng loạt, sinh mật khẩu mạnh.
4. **IP Manager & Batch Configuration**: Đọc/đổi IP, Subnet, Gateway, DNS, DHCP/Static, đổi port, kiểm tra trùng IP, đổi IP hàng loạt tự tăng, Reboot, đồng bộ thời gian ONVIF.
5. **Imou / DoLynk Module**: Tích hợp `open.imoulife.com` (MD5 `sign`, `accessToken`, `deviceBaseList`, `restartDevice`, `setNightVisionMode`, `modifyFrameReverseStatus`, `setDeviceSnapEnhanced`) kèm bảng ma trận Supported/Not Supported theo từng Model.
6. **Port Scanner (1–65535)**, **ONVIF Manager**, **RTSP Tools**, **Scan History & Compare Scan (Before/After)**, **Network Tools**, **Reports (CSV, Excel, PDF)**.

## Cấu trúc thư mục
- `source/`: Toàn bộ mã nguồn Flutter (Dart, Android, iOS, Unit Tests)
- `android/`, `ios/`: Cấu hình build & Entitlements TrollStore
- `docs/`: Tài liệu hướng dẫn sử dụng, build, API, Imou/DoLynk, Driver
- `reports/`: Báo cáo phân tích source gốc và báo cáo kiểm thử
- `scripts/`: Script tự động build APK và đóng gói IPA TrollStore
- `.github/workflows/`: CI/CD GitHub Actions (Test, Android APK, iOS TrollStore IPA trên macOS Runner, Release)
- `Build/`: Chứa `ScanCameraProfessional.apk`, `ScanCameraProfessional.ipa`, `README_BUILD.txt`
