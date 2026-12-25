import '../models/camera_device.dart';

/// Cơ sở dữ liệu MAC OUI (24-bit prefix) cho các hãng camera CCTV phổ biến.
class OuiDatabase {
  static final Map<String, CameraBrand> _ouiPrefixes = {
    // Dahua / Imou / KBVision
    '3C:EF:8C': CameraBrand.dahua,
    '90:02:A9': CameraBrand.dahua,
    'E0:50:8B': CameraBrand.dahua,
    'A0:BD:1D': CameraBrand.dahua,
    '4C:11:BF': CameraBrand.dahua,
    'B4:A3:82': CameraBrand.dahua,
    'D4:43:0E': CameraBrand.dahua,
    'E4:24:6C': CameraBrand.dahua,
    '14:A7:8B': CameraBrand.dahua,
    'A8:31:62': CameraBrand.imou,
    '08:ED:ED': CameraBrand.dahua,
    '74:C9:29': CameraBrand.imou,
    'F8:CE:07': CameraBrand.imou,

    // Hikvision / Ezviz
    'C0:56:E3': CameraBrand.hikvision,
    '44:19:B6': CameraBrand.hikvision,
    'BC:AD:28': CameraBrand.hikvision,
    '54:C4:15': CameraBrand.hikvision,
    '28:57:BE': CameraBrand.hikvision,
    'C4:2F:90': CameraBrand.hikvision,
    'A4:14:37': CameraBrand.hikvision,
    '4C:BD:8F': CameraBrand.hikvision,
    '18:68:CB': CameraBrand.hikvision,
    'E0:CA:3C': CameraBrand.ezviz,
    'C8:02:8F': CameraBrand.ezviz,

    // TP-Link VIGI
    '50:C7:BF': CameraBrand.tplinkVigi,
    'B0:95:75': CameraBrand.tplinkVigi,
    '98:DA:C4': CameraBrand.tplinkVigi,
    '1C:3B:F3': CameraBrand.tplinkVigi,

    // Axis Communications
    '00:40:8C': CameraBrand.axis,
    'AC:CC:8E': CameraBrand.axis,
    'B8:A4:4F': CameraBrand.axis,
    'E8:27:25': CameraBrand.axis,

    // Uniview (UNV)
    '48:EA:63': CameraBrand.uniview,
    '6C:F1:7E': CameraBrand.uniview,
    'D8:13:99': CameraBrand.uniview,

    // Tiandy
    '00:1B:C7': CameraBrand.tiandy,
    '40:2C:76': CameraBrand.tiandy,

    // Reolink
    'EC:71:DB': CameraBrand.reolink,
    'D8:EB:46': CameraBrand.reolink,

    // Vivotek
    '00:02:D1': CameraBrand.vivotek,

    // Bosch
    '00:07:5F': CameraBrand.bosch,
    '00:1C:44': CameraBrand.bosch,

    // Panasonic
    '00:80:F0': CameraBrand.panasonic,
    'BC:C3:42': CameraBrand.panasonic,

    // Hanwha Vision (Samsung Techwin / Wisenet)
    '00:09:18': CameraBrand.hanwha,
    '00:16:6C': CameraBrand.hanwha,
    'E4:30:22': CameraBrand.hanwha,

    // Provision-ISR
    '00:18:AE': CameraBrand.provisionIsr,
  };

  static String normalizeMac(String rawMac) {
    final cleaned = rawMac.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '').toUpperCase();
    if (cleaned.length < 6) return rawMac.toUpperCase();
    final pairs = <String>[];
    for (int i = 0; i + 1 < cleaned.length && pairs.length < 6; i += 2) {
      pairs.add(cleaned.substring(i, i + 2));
    }
    return pairs.join(':');
  }

  static CameraBrand lookupBrand(String mac) {
    final norm = normalizeMac(mac);
    if (norm.length < 8) return CameraBrand.unknown;
    final prefix = norm.substring(0, 8);
    return _ouiPrefixes[prefix] ?? CameraBrand.unknown;
  }

  static String lookupVendorName(String mac) {
    final brand = lookupBrand(mac);
    return brand == CameraBrand.unknown ? 'Không xác định' : brand.displayName;
  }
}
