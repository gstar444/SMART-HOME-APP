import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// एक ESP32 का जवाब: उसका ID और IP।
class FoundBoard {
  const FoundBoard({required this.id, required this.ip});
  final String id;
  final String ip;
  String get url => 'http://$ip/';
}

/// UDP broadcast: "SHDISCOVER" भेजें, हर ESP32 का जवाब (JSON {id, ip}) इकट्ठा करें।
/// [wait] तक जवाब लेता है, और सारे unique boards लौटाता है।
Future<List<FoundBoard>> discoverBoards({
  Duration wait = const Duration(milliseconds: 1200),
}) async {
  final found = <String, FoundBoard>{};
  RawDatagramSocket? sock;
  try {
    sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    sock.broadcastEnabled = true;
    sock.listen((event) {
      if (event != RawSocketEvent.read) return;
      final dg = sock!.receive();
      if (dg == null) return;
      try {
        final m = jsonDecode(utf8.decode(dg.data)) as Map<String, dynamic>;
        final id = m['id'] as String?;
        final ip = m['ip'] as String?;
        if (id != null && ip != null && id.startsWith('sh-')) {
          found[id] = FoundBoard(id: id, ip: ip);
        }
      } catch (_) {
        // अनजान संदेश: अनदेखा
      }
    });
    final payload = utf8.encode('SHDISCOVER');
    for (final addr in ['255.255.255.255']) {
      sock.send(payload, InternetAddress(addr), 47808);
    }
    await Future<void>.delayed(wait);
  } catch (_) {
    // नेटवर्क या अनुमति की समस्या: जो मिला वही लौटाएँ
  } finally {
    sock?.close();
  }
  return found.values.toList();
}
