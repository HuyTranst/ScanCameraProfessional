# Hướng Dẫn Build – Android APK & iOS IPA (TrollStore)

## 1. Build Android APK (Windows / Linux / macOS)
Chạy script:
```powershell
powershell -ExecutionPolicy Bypass -File D:\ScanCamera_Pro\scripts\build_android.ps1
```
Hoặc thủ công:
```bash
cd D:\ScanCamera_Pro\source
flutter pub get
flutter build apk --release
```
File xuất ra: `D:\ScanCamera_Pro\Build\ScanCameraProfessional.apk`.

## 2. Build iOS IPA cho TrollStore (macOS / GitHub Actions)
- **Yêu cầu:** macOS + Xcode + Flutter SDK (`--no-codesign`), không cần tài khoản Apple Developer trả phí.
- **Kiểm tra cấu hình iOS:**
  - `Bundle ID`: `com.scancamera.pro.scanCameraPro`
  - `Info.plist`: đã khai báo `NSLocalNetworkUsageDescription`, `NSBonjourServices` (`_onvif._tcp`, `_rtsp._tcp`, `_http._tcp`), `NSFaceIDUsageDescription`, `NSAppTransportSecurity`.
  - `ios/Entitlements.plist`: khai báo `platform-application` và `com.apple.developer.networking.multicast`.
- **Chạy tự động trên GitHub Actions:**
  Workflow `.github/workflows/build_and_release.yml` chạy `flutter build ios --release --no-codesign` trên `macos-latest`, sau đó gọi `scripts/build_ios_trollstore.sh` để tạo `Build/ScanCameraProfessional.ipa` và upload lên Artifacts / GitHub Releases.
- **Tương thích TrollStore:** Tương thích với các thiết bị iOS/iPadOS hỗ trợ TrollStore (iOS 14.0 – 17.0 tùy thiết bị được TrollStore hỗ trợ; không áp dụng cho các phiên bản iOS không có TrollStore).
