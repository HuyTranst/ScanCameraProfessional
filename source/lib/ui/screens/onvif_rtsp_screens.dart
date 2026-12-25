import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/drivers/onvif_driver.dart';
import '../../core/drivers/rtsp_driver.dart';
import '../../core/models/camera_device.dart';
import '../../core/theme/app_theme.dart';
import '../widgets/common_widgets.dart';

class OnvifManagerScreen extends StatefulWidget {
  const OnvifManagerScreen({super.key});

  @override
  State<OnvifManagerScreen> createState() => _OnvifManagerScreenState();
}

class _OnvifManagerScreenState extends State<OnvifManagerScreen> {
  final OnvifDriver _onvif = OnvifDriver();
  final TextEditingController _ipCtrl = TextEditingController(text: '192.168.1.108');
  final TextEditingController _portCtrl = TextEditingController(text: '80');
  final TextEditingController _userCtrl = TextEditingController(text: 'admin');
  final TextEditingController _passCtrl = TextEditingController();

  Map<String, String>? _devInfo;
  List<String> _profiles = [];
  String? _rtspUri;
  String _log = '';
  bool _busy = false;

  @override
  void dispose() {
    _ipCtrl.dispose();
    _portCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchAll() async {
    setState(() {
      _busy = true;
      _log = 'Đang kết nối ONVIF Device & Media Service...';
    });
    final ip = _ipCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? 80;
    final user = _userCtrl.text.trim();
    final pass = _passCtrl.text;

    final info = await _onvif.getDeviceInformation(ip: ip, port: port, username: user, password: pass);
    final profiles = await _onvif.getProfiles(ip: ip, port: port, username: user, password: pass);
    String? uri;
    if (profiles.isNotEmpty) {
      uri = await _onvif.getStreamUri(
        ip: ip,
        port: port,
        username: user,
        password: pass,
        profileToken: profiles.first,
      );
    }

    if (mounted) {
      setState(() {
        _busy = false;
        _devInfo = info;
        _profiles = profiles;
        _rtspUri = uri;
        _log = info != null
            ? 'Kết nối ONVIF thành công (${profiles.length} profiles)'
            : 'Không lấy được thông tin ONVIF (kiểm tra IP/Port/Auth)';
      });
    }
  }

  Future<void> _ptz(double x, double y, double z) async {
    if (_profiles.isEmpty) return;
    final ip = _ipCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? 80;
    await _onvif.ptzMove(
      ip: ip,
      port: port,
      username: _userCtrl.text.trim(),
      password: _passCtrl.text,
      profileToken: _profiles.first,
      x: x,
      y: y,
      zoom: z,
    );
    await Future.delayed(const Duration(milliseconds: 500));
    await _onvif.ptzStop(
      ip: ip,
      port: port,
      username: _userCtrl.text.trim(),
      password: _passCtrl.text,
      profileToken: _profiles.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionHeader(
          title: 'ONVIF Manager',
          subtitle: 'WS-Discovery • Device Information • Profiles • RTSP URI • PTZ • System Time • Reboot',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(controller: _ipCtrl, decoration: const InputDecoration(labelText: 'Camera IP')),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(controller: _portCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'ONVIF Port')),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: TextField(controller: _userCtrl, decoration: const InputDecoration(labelText: 'Username'))),
                    const SizedBox(width: 10),
                    Expanded(child: TextField(controller: _passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Password'))),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      onPressed: _busy ? null : _fetchAll,
                      icon: const Icon(Icons.sync),
                      label: const Text('Lấy Info & Profiles'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () async {
                              final ok = await _onvif.setSystemDateTimeNow(
                                ip: _ipCtrl.text.trim(),
                                port: int.tryParse(_portCtrl.text.trim()) ?? 80,
                                username: _userCtrl.text.trim(),
                                password: _passCtrl.text,
                              );
                              if (mounted) {
                                setState(() => _log = ok ? 'Đồng bộ thời gian thành công' : 'Đồng bộ thời gian thất bại');
                              }
                            },
                      icon: const Icon(Icons.access_time),
                      label: const Text('Sync Time'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : () async {
                              final ok = await _onvif.systemReboot(
                                ip: _ipCtrl.text.trim(),
                                port: int.tryParse(_portCtrl.text.trim()) ?? 80,
                                username: _userCtrl.text.trim(),
                                password: _passCtrl.text,
                              );
                              if (mounted) {
                                setState(() => _log = ok ? 'Đã gửi lệnh Reboot ONVIF' : 'Reboot thất bại');
                              }
                            },
                      icon: const Icon(Icons.restart_alt),
                      label: const Text('Reboot'),
                    ),
                  ],
                ),
                if (_log.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(_log, style: const TextStyle(color: AppTheme.accentCyan, fontSize: 12)),
                  ),
              ],
            ),
          ),
        ),
        if (_devInfo != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('ONVIF Device Information', style: TextStyle(fontWeight: FontWeight.w700)),
                  const Divider(),
                  Text('Manufacturer: ${_devInfo!['manufacturer']}'),
                  Text('Model: ${_devInfo!['model']}'),
                  Text('Firmware: ${_devInfo!['firmware']}'),
                  Text('Serial: ${_devInfo!['serial']}'),
                  Text('Profiles: ${_profiles.join(', ')}'),
                  if (_rtspUri != null) SelectableText('RTSP URI: $_rtspUri', style: const TextStyle(color: AppTheme.accentCyan)),
                ],
              ),
            ),
          ),
        if (_profiles.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  const Text('Điều khiển PTZ nhanh', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(onPressed: () => _ptz(-0.5, 0, 0), icon: const Icon(Icons.arrow_back)),
                      IconButton(onPressed: () => _ptz(0, 0.5, 0), icon: const Icon(Icons.arrow_upward)),
                      IconButton(onPressed: () => _ptz(0, -0.5, 0), icon: const Icon(Icons.arrow_downward)),
                      IconButton(onPressed: () => _ptz(0.5, 0, 0), icon: const Icon(Icons.arrow_forward)),
                      IconButton(onPressed: () => _ptz(0, 0, 0.5), icon: const Icon(Icons.zoom_in)),
                      IconButton(onPressed: () => _ptz(0, 0, -0.5), icon: const Icon(Icons.zoom_out)),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class RtspToolsScreen extends StatefulWidget {
  const RtspToolsScreen({super.key});

  @override
  State<RtspToolsScreen> createState() => _RtspToolsScreenState();
}

class _RtspToolsScreenState extends State<RtspToolsScreen> {
  final RtspDriver _rtsp = RtspDriver();
  CameraBrand _brand = CameraBrand.dahua;
  final TextEditingController _ipCtrl = TextEditingController(text: '192.168.1.108');
  final TextEditingController _portCtrl = TextEditingController(text: '554');
  final TextEditingController _userCtrl = TextEditingController(text: 'admin');
  final TextEditingController _passCtrl = TextEditingController();
  final TextEditingController _urlCtrl = TextEditingController();
  bool _mainStream = true;
  bool _testing = false;
  RtspProbeResult? _probeResult;

  @override
  void initState() {
    super.initState();
    _regenUrl();
  }

  void _regenUrl() {
    _urlCtrl.text = RtspDriver.generateRtspUrl(
      brand: _brand,
      ip: _ipCtrl.text.trim(),
      port: int.tryParse(_portCtrl.text.trim()) ?? 554,
      username: _userCtrl.text.trim(),
      password: _passCtrl.text,
      mainStream: _mainStream,
    );
  }

  Future<void> _testRtsp() async {
    setState(() => _testing = true);
    final res = await _rtsp.probeRtsp(
      rtspUrl: _urlCtrl.text.trim(),
      username: _userCtrl.text.trim(),
      password: _passCtrl.text,
    );
    if (mounted) {
      setState(() {
        _testing = false;
        _probeResult = res;
      });
    }
  }

  @override
  void dispose() {
    _ipCtrl.dispose();
    _portCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SectionHeader(
          title: 'RTSP Tools & Stream Tester',
          subtitle: 'Sinh RTSP URL đa hãng (Main/Sub Stream), kiểm tra Auth, Codec & Resolution từ SDP',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                DropdownButtonFormField<CameraBrand>(
                  initialValue: _brand,
                  decoration: const InputDecoration(labelText: 'Hãng Camera'),
                  items: CameraBrand.values
                      .where((b) => b != CameraBrand.unknown)
                      .map((b) => DropdownMenuItem(value: b, child: Text(b.displayName)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _brand = v;
                        _regenUrl();
                      });
                    }
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _ipCtrl,
                        decoration: const InputDecoration(labelText: 'IP Camera'),
                        onChanged: (_) => _regenUrl(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _portCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Port'),
                        onChanged: (_) => _regenUrl(),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _userCtrl,
                        decoration: const InputDecoration(labelText: 'Username'),
                        onChanged: (_) => _regenUrl(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _passCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(labelText: 'Password'),
                        onChanged: (_) => _regenUrl(),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_mainStream ? 'Main Stream (HD)' : 'Sub Stream (SD)'),
                  value: _mainStream,
                  onChanged: (v) => setState(() {
                    _mainStream = v;
                    _regenUrl();
                  }),
                ),
                TextField(
                  controller: _urlCtrl,
                  decoration: InputDecoration(
                    labelText: 'RTSP URL',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.copy),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: _urlCtrl.text));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Đã sao chép RTSP URL')),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _testing ? null : _testRtsp,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(_testing ? 'Đang kiểm tra...' : 'TEST RTSP & AUTH'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_probeResult != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      StatusBadge(
                        label: _probeResult!.reachable ? 'REACHABLE' : 'FAILED',
                        color: _probeResult!.reachable ? AppTheme.accentEmerald : AppTheme.accentRose,
                      ),
                      const SizedBox(width: 8),
                      if (_probeResult!.codec.isNotEmpty)
                        StatusBadge(label: _probeResult!.codec, color: AppTheme.accentCyan),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(_probeResult!.statusMessage),
                  if (_probeResult!.resolution.isNotEmpty)
                    Text('Resolution: ${_probeResult!.resolution}', style: const TextStyle(color: AppTheme.textSecondary)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
