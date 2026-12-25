# Hướng Dẫn Sử Dụng – Scan Camera Professional

1. **Kết nối Wi-Fi cùng lớp mạng LAN với hệ thống camera** (tắt 4G/5G hoặc đảm bảo ứng dụng được cấp quyền Vị trí / Local Network để đọc đúng IP Wi-Fi).
2. **Thiết lập kho mật khẩu (`SET PASS`)**:
   - Mở `SET PASS` từ nút nổi bật trên Dashboard hoặc thanh điều hướng.
   - Thêm tài khoản theo hãng (`Dahua`, `Hikvision`, `Imou`...) hoặc theo Model / Camera riêng.
   - Mật khẩu được mã hóa AES-256 trên Android Keystore / iOS Keychain và bảo vệ bằng sinh trắc học.
3. **Quét mạng LAN (`SCAN ALL` / `Scan Camera`)**:
   - Chọn chế độ quét phù hợp: `Scan All Brands`, `Scan theo hãng`, `Scan All Live IP`, `Scan IP tùy chỉnh`, `Scan nhiều Subnet`, hoặc `Import TXT / CSV`.
4. **Cấu hình IP & Port (`IP Manager` / `Batch Configuration`)**:
   - Kiểm tra xung đột IP trước khi gán IP tĩnh mới.
   - Dùng tính năng tự tăng IP (`192.168.1.201 → .202 → .203...`) để đổi IP hàng loạt.
5. **Quản lý Imou Cloud (`Imou / DoLynk`)**:
   - Nhập `App ID` và `App Secret` từ console `open.imoulife.com`, chọn Data Center (`ap-southeast`, `eu`, `us`, `cn`) và đăng nhập để quản lý thiết bị từ xa.
6. **So sánh lịch sử (`Compare Scan`) & Xuất báo cáo (`Reports`)**:
   - Chọn 2 phiên quét Before/After để phát hiện camera mới, mất kết nối, đổi IP/Port/Firmware.
   - Xuất báo cáo CSV, Excel (`.xlsx`), PDF (`.pdf`) gửi khách hàng (mật khẩu không bao giờ xuất hiện trong báo cáo).
