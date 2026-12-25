# Báo Cáo Phân Tích Source Gốc – Scan Camera Professional

## 1. Tổng quan thư mục tham khảo

### 1.1. `D:\11\ScanCamera`
- **Loại source:** APK đã decompile (`resources/base.apk`, `sources/`).
- **Package thực tế trong `AndroidManifest.xml`:** `com.dreame.movahome` (v1.6.9.651, `compileSdkVersion=36`, `minSdkVersion=24`), kèm thư viện Flutter/React Native/IoT (`flutter_assets`, `okhttp3`, `kotlin`).
- **Nhận xét kỹ thuật:** Thư mục `ScanCamera` hiện tại chứa mã nguồn decompile của ứng dụng `com.dreame.movahome` chứ không phải app quét camera CCTV chuyên dụng. Do đó, các giao thức quét CCTV chuẩn (Dahua/Imou DHIP UDP 37810, Hikvision SADP UDP 37020, ONVIF WS-Discovery UDP 3702, SSDP 1900, RTSP 554, HTTP/HTTPS Digest Auth) cần được xây dựng mới hoàn toàn theo đặc tả giao thức chuẩn xác và tài liệu kỹ thuật đã xác minh.

### 1.2. `D:\11\DoLynk-Care`
- **Loại source:** APK đã decompile (`package="com.cesoftware.ecloud"`, version `2.560.60`, `compileSdkVersion=36`, `minSdkVersion=24`).
- **Kiến trúc & Công nghệ:**
  - Hybrid **Flutter + Native Android** (`com.dahuatech.ecloud.fnativelib`, `ExBoostFlutterActivity`, `flutter_assets`).
  - Networking: `okhttp3` + `retrofit2` (`com.dahuatech.retrofitlib`).
  - Core modules:
    - `com.dahuatech.autonet.dhcorecommon.bean`: định nghĩa đầy đủ các DTO request/response cho thiết bị Imou / Dahua Cloud (`DeviceBindParam`, `DeviceChangePwdParam`, `DeviceVerifyPasswordParam`, `DeviceDeviceInfoParam`, `DeviceQueryParam`, `DeviceUpdateParam`, `FrameReverseStatusConfigParam`, `ControlResetPTZParam`, `AddPresetParam`, `ChannelUpgradeParam`, `CreateIotTunnelServerParam`).
    - `com.dahuatech.autonet.smbdevicesetandroid.bean`: cấu hình thiết bị nâng cao (`QueryDeviceOsdParam`, `SetDeviceOsdParam`, `FrameReverseStatusParam`, `ModifyFrameReverseStatusParam`, `ConfigDeviceAbilityParam`, `QueryDeviceAbilityEnableParam`).
    - `com.dahuatech.care.entitydefine`: định nghĩa model `Device`, `DeviceInfo`, `ChannelInfo`, `UniDeviceInfo`, `GatewayInfo`, `WlanInfo`, `UpgradeInfo`.

## 2. Xác minh Giao thức & API Thực tế

### 2.1. Giao thức Quét LAN Dahua & Imou (DHDiscover / DHIP)
- **Cổng UDP:** `37810` (Broadcast / Unicast).
- **Cổng NetSDK:** `37777` (TCP).
- **Cổng Web:** `80` (HTTP) / `443` (HTTPS).
- **Cấu trúc gói tin gửi đi (32-byte header + JSON):**
  - `0..3`: `0x20, 0x00, 0x00, 0x00`
  - `4..7`: `DHIP` (`0x44, 0x48, 0x49, 0x50`)
  - `16..19` & `24..27`: độ dài JSON (uint32 little-endian)
  - Payload: `{"method":"DHDiscover.search","params":{"mac":"","uni":0}}`
- **Giải mã phản hồi (`client.notifyDevInfo`):**
  - Trích xuất `SerialNo`, `mac`, `Vendor`, `DeviceClass`, `DeviceType`, `MachineName`, `Version`, `Port`, `HttpPort`, `Init`, `IPv4Address` (`IPAddress`, `SubnetMask`, `DefaultGateway`, `DhcpEnable`).
  - **Bitmask kích hoạt `Init`:** `(initVal > 1) || ((initVal & 2) != 0)` là ĐÃ KÍCH HOẠT; `0` hoặc `1` là chưa kích hoạt.
  - **Khóa định danh:** `ip + "_" + serialNo` để tránh ghi đè khi 1 thiết bị có 2 interface (LAN + Wi-Fi).
  - **Giãn cách gói UDP:** gửi unicast cách nhau `>= 2.5ms`, kết hợp **2-Round Sweep** tránh rớt gói trên Wi-Fi.
  - **Phân biệt Dahua vs Imou:** `Vendor` chứa `Lechange` / `Imou` / `LC`, hoặc model bắt đầu bằng `IPC-A`, `IPC-C`, `IPC-F`, `IPC-S`, `Ranger`, `Cruiser`, `Cue`, `Bullet`.

### 2.2. Imou Open Platform API (`open.imoulife.com` / `openapi-*.easy4ip.com`)
- **Xác thực & Ký request (MD5 Signature):**
  - `sign = MD5("time:{time},nonce:{nonce},appSecret:{appSecret}")`
  - Envelope JSON chuẩn:
    ```json
    {
      "id": "<uuid>",
      "system": { "ver": "1.0", "appId": "<appId>", "sign": "<md5>", "time": 1700000000, "nonce": "<nonce>" },
      "params": { ... }
    }
    ```
- **Các endpoint đã xác minh:**
  - `POST /openapi/accessToken` (lấy `accessToken` dạng `At_...` bằng `appId` + `appSecret`)
  - `POST /openapi/deviceBaseList` / `POST /openapi/deviceList` (danh sách thiết bị, `deviceId`, `status`, `channels`, `version`, `deviceModel`)
  - `POST /openapi/deviceOnline` (kiểm tra trạng thái online/offline)
  - `POST /openapi/restartDevice` (khởi động lại thiết bị)
  - `POST /openapi/setDeviceSnap` / `setDeviceSnapEnhanced` (chụp ảnh nhanh)
  - `POST /openapi/getNightVisionMode` / `setNightVisionMode` (cấu hình chế độ ban đêm)
  - `POST /openapi/frameReverseStatus` / `modifyFrameReverseStatus` (lật khung hình)
  - `POST /openapi/device.password.set` / `modifyDevicePwd` (đổi mật khẩu thiết bị theo capability hỗ trợ)

### 2.3. Các giao thức đa hãng khác trong LAN
- **ONVIF WS-Discovery:** UDP Multicast `239.255.255.250:3702` với SOAP `Probe`, kết hợp ONVIF Device Service (`/onvif/device_service`) và Media Service (`/onvif/media_service`) qua HTTP + WS-UsernameToken / HTTP Digest.
- **Hikvision SADP:** UDP Multicast `239.255.255.250:37020` (XML `<Probe><Uuid>...</Uuid><Types>inquiry</Types></Probe>`) + ISAPI (`/ISAPI/System/deviceInfo`, `/ISAPI/System/Network/interfaces`, `/ISAPI/Security/users`, `/ISAPI/System/reboot`).
- **SSDP / UPnP:** UDP Multicast `239.255.255.250:1900` (`M-SEARCH * HTTP/1.1`).
- **RTSP Probe:** TCP `554` / `8554` (`OPTIONS`, `DESCRIBE` với Basic/Digest Auth) để kiểm tra stream, codec (H.264/H.265), độ phân giải từ SDP.
- **TCP Connect & Banner Grabbing + MAC/OUI Lookup:** Phân loại Dahua, Hikvision, Imou, KBVision, Ezviz, TP-Link VIGI, Axis, Uniview, Tiandy, Reolink, Vivotek, Bosch, Panasonic, Hanwha, Provision-ISR.

## 3. Lựa chọn Công nghệ cho Dự án Mới (`D:\ScanCamera_Pro`)

- **Framework:** **Flutter (Dart)** – tương đồng với kiến trúc hiện đại của `DoLynk-Care`, hỗ trợ trực tiếp `RawDatagramSocket` (UDP multicast/broadcast/unicast), `Socket` (TCP port scanner 1–65535 & RTSP/HTTP), `sqflite` + mã hóa AES-256 cho dữ liệu nhạy cảm, `flutter_secure_storage` (Android Keystore + iOS Keychain), `local_auth` (sinh trắc học), và build đa nền tảng:
  - **Android APK:** Build trực tiếp trên Windows bằng Android SDK (`android-34`/`android-36`) -> `D:\ScanCamera_Pro\Build\ScanCameraProfessional.apk`.
  - **iOS IPA (TrollStore):** Build trên GitHub Actions `macos-latest` (`flutter build ios --release --no-codesign`) + đóng gói `Payload/Runner.app` với `Info.plist` & `Entitlements.plist` phù hợp TrollStore -> `D:\ScanCamera_Pro\Build\ScanCameraProfessional.ipa`.
