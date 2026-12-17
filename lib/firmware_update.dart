import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// GitHub Release में ये दो फ़ाइलें होनी चाहिए: firmware का .bin और उसका .md5।
const String kFirmwareRepo = 'gstar444/SMART-HOME-APP';
const String kFirmwareBinName = 'esp32_smart_home.bin';
const String kFirmwareMd5Name = 'esp32_smart_home.bin.md5';

class FirmwareRelease {
  const FirmwareRelease({
    required this.version,
    required this.binUrl,
    required this.md5Url,
  });

  final String version;
  final String binUrl;
  final String md5Url;
}

/// सबसे नया Release (tag जैसे "fw-4.1.0")। कुछ न मिले या नेटवर्क न हो तो null।
Future<FirmwareRelease?> fetchLatestFirmware() async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.getUrl(
      Uri.parse('https://api.github.com/repos/$kFirmwareRepo/releases/latest'),
    );
    req.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
    req.headers.set(HttpHeaders.userAgentHeader, 'GSTAR-HOME-app');
    final res = await req.close();
    if (res.statusCode != 200) return null;
    final body = await res.transform(utf8.decoder).join();
    final j = jsonDecode(body) as Map<String, dynamic>;
    final tag = (j['tag_name'] as String?) ?? '';
    final version = tag.startsWith('fw-') ? tag.substring(3) : tag;
    String? binUrl;
    String? md5Url;
    for (final a in (j['assets'] as List<dynamic>? ?? const [])) {
      final m = a as Map<String, dynamic>;
      final name = (m['name'] as String?) ?? '';
      final url = (m['browser_download_url'] as String?) ?? '';
      if (name == kFirmwareBinName) binUrl = url;
      if (name == kFirmwareMd5Name) md5Url = url;
    }
    if (version.isEmpty || binUrl == null || md5Url == null) return null;
    return FirmwareRelease(version: version, binUrl: binUrl, md5Url: md5Url);
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// "4.1.0" > "4.0.0"? (सिर्फ़ तीन हिस्से तुलना)
bool isNewerVersion(String latest, String current) {
  List<int> parts(String v) =>
      v.split('.').map((x) => int.tryParse(x) ?? 0).toList();
  final a = parts(latest);
  final b = parts(current);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0;
    final y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}

Future<Uint8List?> _download(String url) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.getUrl(Uri.parse(url));
    req.headers.set(HttpHeaders.userAgentHeader, 'GSTAR-HOME-app');
    final res = await req.close();
    if (res.statusCode != 200) return null;
    final bytes = <int>[];
    await for (final chunk in res) {
      bytes.addAll(chunk);
    }
    return Uint8List.fromList(bytes);
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// .bin डाउनलोड करके उसका MD5 जाँचे। सही हो तो bytes, वरना null।
Future<Uint8List?> downloadVerifiedFirmware(FirmwareRelease r) async {
  final md5Bytes = await _download(r.md5Url);
  if (md5Bytes == null) return null;
  final expected = utf8.decode(md5Bytes).trim().split(RegExp(r'\s+')).first;
  final bin = await _download(r.binUrl);
  if (bin == null) return null;
  final actual = md5.convert(bin).toString();
  return actual == expected.toLowerCase() ? bin : null;
}

/// फ़र्मवेयर बोर्ड को भेजें (token से)। सफल हो तो null, वरना गलती का संदेश।
Future<String?> uploadFirmware({
  required String boardUrl,
  required String token,
  required Uint8List bin,
}) async {
  final base = boardUrl.endsWith('/')
      ? boardUrl.substring(0, boardUrl.length - 1)
      : boardUrl;
  final hash = md5.convert(bin).toString();
  final boundary = 'gstarfw${DateTime.now().microsecondsSinceEpoch}';
  final head = utf8.encode(
    '--$boundary\r\nContent-Disposition: form-data; name="firmware"; '
    'filename="firmware.bin"\r\nContent-Type: application/octet-stream\r\n\r\n',
  );
  final tail = utf8.encode('\r\n--$boundary--\r\n');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final req = await client.postUrl(Uri.parse('$base/api/v2/ota'));
    req.headers.set(
      HttpHeaders.contentTypeHeader,
      'multipart/form-data; boundary=$boundary',
    );
    req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    req.headers.set('X-MD5', hash);
    req.contentLength = head.length + bin.length + tail.length;
    req.add(head);
    req.add(bin);
    req.add(tail);
    final res = await req.close().timeout(const Duration(minutes: 3));
    final text = await res.transform(utf8.decoder).join();
    if (res.statusCode == 200) return null;
    return 'HTTP ${res.statusCode}: $text';
  } catch (e) {
    return 'upload failed: $e';
  } finally {
    client.close(force: true);
  }
}
