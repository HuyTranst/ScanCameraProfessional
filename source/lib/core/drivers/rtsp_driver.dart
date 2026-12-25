import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../models/camera_device.dart';

class RtspProbeResult {
  final bool reachable;
  final bool authRequired;
  final bool authSuccess;
  final String codec;
  final String resolution;
  final String statusMessage;
  final String rawSdp;

  const RtspProbeResult({
    required this.reachable,
    this.authRequired = false,
    this.authSuccess = false,
    this.codec = '',
    this.resolution = '',
    this.statusMessage = '',
    this.rawSdp = '',
  });
}

/// Driver kiểm tra và sinh đường dẫn RTSP đa hãng.
class RtspDriver {
  static String generateRtspUrl({
    required CameraBrand brand,
    required String ip,
    int port = 554,
    String username = 'admin',
    String password = '',
    bool mainStream = true,
    int channel = 1,
  }) {
    final auth = password.isNotEmpty
        ? '${Uri.encodeComponent(username)}:${Uri.encodeComponent(password)}@'
        : (username.isNotEmpty ? '${Uri.encodeComponent(username)}@' : '');
    final subtype = mainStream ? 0 : 1;
    final hikStream = mainStream ? 1 : 2;

    switch (brand) {
      case CameraBrand.dahua:
      case CameraBrand.imou:
      case CameraBrand.kbvision:
        return 'rtsp://$auth$ip:$port/cam/realmonitor?channel=$channel&subtype=$subtype';
      case CameraBrand.hikvision:
      case CameraBrand.ezviz:
        return 'rtsp://$auth$ip:$port/Streaming/Channels/${channel}0$hikStream';
      case CameraBrand.uniview:
        return 'rtsp://$auth$ip:$port/unicast/c$channel/s$subtype/live';
      case CameraBrand.tplinkVigi:
        return 'rtsp://$auth$ip:$port/stream${mainStream ? 1 : 2}';
      case CameraBrand.reolink:
        return 'rtsp://$auth$ip:$port/h264Preview_0${channel}_${mainStream ? 'main' : 'sub'}';
      case CameraBrand.axis:
        return 'rtsp://$auth$ip:$port/axis-media/media.amp';
      case CameraBrand.tiandy:
        return 'rtsp://$auth$ip:$port/$channel/${mainStream ? 1 : 2}';
      case CameraBrand.hanwha:
        return 'rtsp://$auth$ip:$port/profile${mainStream ? 2 : 3}/media.smp';
      default:
        return 'rtsp://$auth$ip:$port/stream${mainStream ? 1 : 2}';
    }
  }

  /// Kiểm tra RTSP OPTIONS + DESCRIBE, trích xuất codec/resolution từ SDP nếu có.
  Future<RtspProbeResult> probeRtsp({
    required String rtspUrl,
    String? username,
    String? password,
    Duration timeout = const Duration(seconds: 4),
  }) async {
    final uri = Uri.tryParse(rtspUrl);
    if (uri == null || uri.host.isEmpty) {
      return const RtspProbeResult(
        reachable: false,
        statusMessage: 'URL RTSP không hợp lệ',
      );
    }

    final host = uri.host;
    final port = uri.hasPort ? uri.port : 554;
    final cleanUri = 'rtsp://$host:$port${uri.path}${uri.hasQuery ? '?${uri.query}' : ''}';

    Socket? socket;
    try {
      socket = await Socket.connect(host, port, timeout: timeout);
      final resp1 = await _sendRtspCommand(
        socket,
        'DESCRIBE $cleanUri RTSP/1.0\r\nCSeq: 1\r\nAccept: application/sdp\r\nUser-Agent: ScanCameraPro/1.0\r\n\r\n',
        timeout,
      );

      if (resp1.isEmpty) {
        return const RtspProbeResult(
          reachable: true,
          statusMessage: 'Kết nối TCP thành công nhưng không có phản hồi RTSP',
        );
      }

      if (resp1.contains('401 Unauthorized')) {
        if (username == null || username.isEmpty || password == null) {
          return const RtspProbeResult(
            reachable: true,
            authRequired: true,
            authSuccess: false,
            statusMessage: 'Yêu cầu xác thực RTSP (401 Unauthorized)',
          );
        }

        final authHeader = _buildRtspAuthHeader(resp1, cleanUri, username, password);
        if (authHeader == null) {
          return const RtspProbeResult(
            reachable: true,
            authRequired: true,
            authSuccess: false,
            statusMessage: 'Không hỗ trợ kiểu xác thực RTSP',
          );
        }

        final resp2 = await _sendRtspCommand(
          socket,
          'DESCRIBE $cleanUri RTSP/1.0\r\nCSeq: 2\r\nAccept: application/sdp\r\nAuthorization: $authHeader\r\nUser-Agent: ScanCameraPro/1.0\r\n\r\n',
          timeout,
        );
        if (resp2.contains('200 OK')) {
          final parsed = _parseSdp(resp2);
          return RtspProbeResult(
            reachable: true,
            authRequired: true,
            authSuccess: true,
            codec: parsed.$1,
            resolution: parsed.$2,
            statusMessage: 'RTSP 200 OK (Đã xác thực)',
            rawSdp: resp2,
          );
        }
        return const RtspProbeResult(
          reachable: true,
          authRequired: true,
          authSuccess: false,
          statusMessage: 'Sai tài khoản RTSP',
        );
      }

      if (resp1.contains('200 OK')) {
        final parsed = _parseSdp(resp1);
        return RtspProbeResult(
          reachable: true,
          authRequired: false,
          authSuccess: true,
          codec: parsed.$1,
          resolution: parsed.$2,
          statusMessage: 'RTSP 200 OK',
          rawSdp: resp1,
        );
      }

      final firstLine = resp1.split('\r\n').first;
      return RtspProbeResult(
        reachable: true,
        statusMessage: 'Phản hồi RTSP: $firstLine',
        rawSdp: resp1,
      );
    } catch (e) {
      return RtspProbeResult(
        reachable: false,
        statusMessage: 'Không kết nối được RTSP ($host:$port): $e',
      );
    } finally {
      socket?.destroy();
    }
  }

  Future<String> _sendRtspCommand(Socket socket, String cmd, Duration timeout) async {
    socket.write(cmd);
    await socket.flush();
    final chunks = <int>[];
    final completer = Completer<String>();
    Timer? timer;

    timer = Timer(timeout, () {
      if (!completer.isCompleted) {
        completer.complete(utf8.decode(chunks, allowMalformed: true));
      }
    });

    final sub = socket.listen(
      (data) {
        chunks.addAll(data);
        final current = utf8.decode(chunks, allowMalformed: true);
        if (current.contains('\r\n\r\n') &&
            (!current.contains('Content-Length:') || chunks.length > 256)) {
          timer?.cancel();
          if (!completer.isCompleted) completer.complete(current);
        }
      },
      onError: (_) {
        timer?.cancel();
        if (!completer.isCompleted) completer.complete(utf8.decode(chunks, allowMalformed: true));
      },
      onDone: () {
        timer?.cancel();
        if (!completer.isCompleted) completer.complete(utf8.decode(chunks, allowMalformed: true));
      },
    );

    final out = await completer.future;
    await sub.cancel();
    return out;
  }

  String? _buildRtspAuthHeader(
    String resp,
    String uri,
    String username,
    String password,
  ) {
    final digestLine = resp
        .split('\r\n')
        .firstWhere((l) => l.toLowerCase().contains('www-authenticate:'), orElse: () => '');
    if (digestLine.toLowerCase().contains('digest')) {
      final realm = RegExp(r'realm="([^"]+)"').firstMatch(digestLine)?.group(1);
      final nonce = RegExp(r'nonce="([^"]+)"').firstMatch(digestLine)?.group(1);
      if (realm != null && nonce != null) {
        final ha1 = md5.convert(utf8.encode('$username:$realm:$password')).toString();
        final ha2 = md5.convert(utf8.encode('DESCRIBE:$uri')).toString();
        final response = md5.convert(utf8.encode('$ha1:$nonce:$ha2')).toString();
        return 'Digest username="$username", realm="$realm", nonce="$nonce", uri="$uri", response="$response"';
      }
    } else if (digestLine.toLowerCase().contains('basic')) {
      final token = base64Encode(utf8.encode('$username:$password'));
      return 'Basic $token';
    }
    return null;
  }

  (String, String) _parseSdp(String response) {
    String codec = '';
    if (response.contains('H265') || response.contains('HEVC')) {
      codec = 'H.265 / HEVC';
    } else if (response.contains('H264')) {
      codec = 'H.264 / AVC';
    } else if (response.contains('MP4V')) {
      codec = 'MPEG-4';
    }

    String resolution = '';
    final dimMatch = RegExp(r'a=x-dimensions:(\d+),(\d+)').firstMatch(response);
    if (dimMatch != null) {
      resolution = '${dimMatch.group(1)}x${dimMatch.group(2)}';
    }
    return (codec, resolution);
  }
}
