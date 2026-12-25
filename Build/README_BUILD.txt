SCAN CAMERA PROFESSIONAL - BUILD ARTIFACTS
============================================

Thư mục xuất bản: D:\ScanCamera_Pro\Build

1. ScanCameraProfessional.apk
   - Nền tảng: Android 7.0+ (minSdkVersion >= 24, khuyến nghị Android 10+)
   - Được build từ D:\ScanCamera_Pro\source bằng Flutter Release build.

2. ScanCameraProfessional.ipa
   - Nền tảng: iOS (TrollStore - không cần Apple Developer trả phí)
   - Được đóng gói từ Runner.app (--no-codesign) trên macOS Runner của GitHub Actions (.github/workflows/build_and_release.yml).
   - Lưu ý: Trên môi trường Windows không thể biên dịch Xcode/iOS trực tiếp. Sau khi đẩy lên GitHub, workflow `Build & Release Scan Camera Professional` sẽ tự động build IPA trên `macos-latest` và xuất artifact/Release để tải về đặt vào D:\ScanCamera_Pro\Build\ScanCameraProfessional.ipa.
