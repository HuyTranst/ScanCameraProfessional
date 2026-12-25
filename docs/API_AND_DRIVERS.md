# Tài Liệu Giao Thức, Drivers & Imou / DoLynk API

## 1. Driver từng hãng
- **Dahua / Imou / KBVision (`DahuaDhipDriver`)**:
  - Discovery: UDP `37810`, 32-byte header (`DHIP`) + JSON `{"method":"DHDiscover.search","params":{"mac":"","uni":0}}`.
  - Parse `client.notifyDevInfo`: giải mã `Init` bitmask (`(initVal > 1) || ((initVal & 2) != 0)`), khóa `ip_serial`, 2-Round Sweep giãn cách `2.5ms`.
  - Cấu hình LAN: HTTP Digest CGI (`/cgi-bin/magicBox.cgi`, `/cgi-bin/configManager.cgi`, `/cgi-bin/userManager.cgi`).
- **Hikvision / Ezviz (`HikvisionSadpDriver`)**:
  - Discovery: UDP Multicast `239.255.255.250:37020` (SADP XML `<Probe>`).
  - Cấu hình LAN: HTTP Digest ISAPI (`/ISAPI/System/deviceInfo`, `/ISAPI/System/Network/interfaces/1/ipAddress`, `/ISAPI/Security/users/1`, `/ISAPI/System/reboot`).
- **ONVIF (`OnvifDriver`)**:
  - Discovery: UDP Multicast `239.255.255.250:3702` (WS-Discovery SOAP `Probe`).
  - SOAP Services: WS-UsernameToken PasswordDigest (`SHA1(Nonce + Created + Password)`) cho `GetDeviceInformation`, `GetProfiles`, `GetStreamUri`, `SetSystemDateAndTime`, `SystemReboot`, `ContinuousMove`/`Stop`.
- **RTSP (`RtspDriver`)**:
  - TCP `554`/`8554` (`DESCRIBE` với Digest/Basic Auth), phân tích SDP (`H.264`/`H.265`, `x-dimensions`), sinh URL chuẩn theo từng hãng.

## 2. Imou / DoLynk Open Platform (`ImouDoLynkService`)
- **Base URL theo Data Center:** `https://openapi-sg.easy4ip.com/openapi`, `openapi-eu.easy4ip.com`, `openapi-us.easy4ip.com`, `openapi.lechange.cn`.
- **Xác thực MD5:** `sign = MD5("time:{time},nonce:{nonce},appSecret:{appSecret}")`.
- **Endpoints đã triển khai:**
  - `POST /openapi/accessToken`
  - `POST /openapi/deviceBaseList`
  - `POST /openapi/restartDevice`
  - `POST /openapi/setNightVisionMode`
  - `POST /openapi/modifyFrameReverseStatus`
  - `POST /openapi/setDeviceSnapEnhanced`
