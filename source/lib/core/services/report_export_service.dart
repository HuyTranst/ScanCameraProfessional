import 'dart:io';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart' as xl;
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/camera_device.dart';
import '../models/scan_history.dart';

/// Xuất báo cáo CSV, Excel (.xlsx) và PDF (.pdf).
/// Bảo mật: Không bao giờ xuất mật khẩu ra bất kỳ báo cáo nào.
class ReportExportService {
  static Future<Directory> _getExportDir() async {
    final dir = await getApplicationDocumentsDirectory();
    final exportDir = Directory(p.join(dir.path, 'reports'));
    if (!await exportDir.exists()) {
      await exportDir.create(recursive: true);
    }
    return exportDir;
  }

  static Future<File> exportDevicesCsv(List<CameraDevice> devices, {String prefix = 'scan_report'}) async {
    final rows = <List<dynamic>>[
      [
        'IP',
        'MAC',
        'Brand',
        'Model',
        'Serial',
        'Firmware',
        'HTTP Port',
        'RTSP Port',
        'SDK Port',
        'Online',
        'DHCP',
        'Gateway',
        'Subnet',
        'Auth Status',
        'RTT (ms)',
        'Source',
      ],
      ...devices.map((d) => [
            d.ip,
            d.mac,
            d.brand.displayName,
            d.model,
            d.serial,
            d.firmware,
            d.httpPort,
            d.rtspPort,
            d.sdkPort,
            d.isOnline ? 'Online' : 'Offline',
            d.isDhcp ? 'DHCP' : 'Static',
            d.gateway,
            d.subnet,
            d.authStatus.label,
            d.responseTimeMs,
            d.discoverySource,
          ]),
    ];

    final csvData = const ListToCsvConverter().convert(rows);
    final dir = await _getExportDir();
    final ts = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File(p.join(dir.path, '${prefix}_$ts.csv'));
    return file.writeAsString(csvData);
  }

  static Future<File> exportDevicesExcel(List<CameraDevice> devices, {String prefix = 'scan_report'}) async {
    final excel = xl.Excel.createExcel();
    final sheet = excel['Cameras'];
    excel.delete('Sheet1');

    final headers = [
      'IP',
      'MAC',
      'Brand',
      'Model',
      'Serial',
      'Firmware',
      'HTTP Port',
      'RTSP Port',
      'SDK Port',
      'Status',
      'Network Mode',
      'Gateway',
      'Auth Status',
      'RTT (ms)',
    ];
    sheet.appendRow(headers.map((h) => xl.TextCellValue(h)).toList());

    for (final d in devices) {
      sheet.appendRow([
        xl.TextCellValue(d.ip),
        xl.TextCellValue(d.mac),
        xl.TextCellValue(d.brand.displayName),
        xl.TextCellValue(d.model),
        xl.TextCellValue(d.serial),
        xl.TextCellValue(d.firmware),
        xl.IntCellValue(d.httpPort),
        xl.IntCellValue(d.rtspPort),
        xl.IntCellValue(d.sdkPort),
        xl.TextCellValue(d.isOnline ? 'Online' : 'Offline'),
        xl.TextCellValue(d.isDhcp ? 'DHCP' : 'Static'),
        xl.TextCellValue(d.gateway),
        xl.TextCellValue(d.authStatus.label),
        xl.IntCellValue(d.responseTimeMs),
      ]);
    }

    final bytes = excel.encode();
    final dir = await _getExportDir();
    final ts = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File(p.join(dir.path, '${prefix}_$ts.xlsx'));
    return file.writeAsBytes(bytes ?? []);
  }

  static Future<File> exportDevicesPdf(
    List<CameraDevice> devices, {
    String title = 'SCAN CAMERA PROFESSIONAL - TECHNICAL REPORT',
    ScanComparisonResult? comparison,
  }) async {
    final pdf = pw.Document();
    final nowStr = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                pw.Text('Generated: $nowStr', style: const pw.TextStyle(fontSize: 10)),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Text('Total Devices: ${devices.length}  |  Note: Passwords are excluded for security.'),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headers: ['IP', 'MAC', 'Brand', 'Model', 'Serial', 'HTTP/RTSP/SDK', 'Mode', 'Auth', 'RTT'],
            data: devices
                .map((d) => [
                      d.ip,
                      d.mac,
                      d.brand.displayName,
                      d.model,
                      d.serial,
                      '${d.httpPort}/${d.rtspPort}/${d.sdkPort}',
                      d.isDhcp ? 'DHCP' : 'Static',
                      d.authStatus.label,
                      '${d.responseTimeMs}ms',
                    ])
                .toList(),
          ),
          if (comparison != null) ...[
            pw.SizedBox(height: 18),
            pw.Text(
              'Compare Scan: ${comparison.baseline.name} vs ${comparison.target.name}',
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
              cellStyle: const pw.TextStyle(fontSize: 8),
              headers: ['Change Type', 'Detail'],
              data: comparison.changes.map((c) => [c.type.label, c.detail]).toList(),
            ),
          ],
        ],
      ),
    );

    final dir = await _getExportDir();
    final ts = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File(p.join(dir.path, 'cctv_report_$ts.pdf'));
    return file.writeAsBytes(await pdf.save());
  }
}
