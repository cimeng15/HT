import 'dart:convert';
import 'dart:io';

import 'pairing.dart';

/// Alamat privat (RFC 1918), tempat hotspot dan WiFi rumah berada.
bool isPrivate(String ip) {
  final p = ip.split('.').map(int.parse).toList();
  return p[0] == 10 ||
      (p[0] == 172 && p[1] >= 16 && p[1] <= 31) ||
      (p[0] == 192 && p[1] == 168);
}

/// Seluruh /24 dari tiap alamat sendiri. Tidak menganggap gateway selalu .1.
List<String> candidates(List<String> ownIps) {
  final result = <String>{};
  for (final own in ownIps.where(isPrivate)) {
    final prefix = own.substring(0, own.lastIndexOf('.'));
    for (var host = 1; host < 255; host++) {
      result.add('$prefix.$host');
    }
  }
  return result.difference(ownIps.toSet()).toList();
}

Future<List<String>> ownAddresses() async {
  final interfaces = await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  );
  // WiFi (wlan0 / en0) dipindai lebih dulu daripada seluler.
  int rank(NetworkInterface i) =>
      i.name.startsWith('wlan') || i.name == 'en0' ? 0 : 1;
  interfaces.sort((a, b) => rank(a) - rank(b));
  return [
    for (final i in interfaces)
      for (final a in i.addresses) a.address,
  ];
}

/// Tanya "siapa kamu" ke satu alamat. null kalau bukan HT.
Future<Device?> probe(String ip, int port) async {
  Socket? socket;
  try {
    socket = await Socket.connect(
      ip,
      port,
      timeout: const Duration(milliseconds: 700),
    );
    socket.write('${jsonEncode({'type': 'who'})}\n');
    final lines = socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .timeout(const Duration(seconds: 2));
    await for (final line in lines) {
      final m = jsonDecode(line);
      if (m is! Map || m['type'] != 'iam') continue;
      return Device(
        id: m['id'] as String,
        name: m['name'] as String,
        platform: m['platform'] as String,
        ip: ip,
      );
    }
  } catch (_) {
    // Tidak ada yang mendengarkan, atau bukan HT.
  } finally {
    socket?.destroy();
  }
  return null;
}

/// Pindai jaringan. [ownId] dikecualikan.
Future<List<Device>> scan(int port, {required String ownId}) async {
  final list = candidates(await ownAddresses());
  const batch = 48;
  final found = <String, Device>{};
  for (var start = 0; start < list.length; start += batch) {
    final results = await Future.wait([
      for (final ip in list.skip(start).take(batch)) probe(ip, port),
    ]);
    for (final device in results.nonNulls) {
      if (device.id != ownId) found[device.id] = device;
    }
  }
  return found.values.toList();
}
