import 'dart:io';

/// Alamat privat (RFC 1918), tempat hotspot HP berada.
bool isPrivate(String ip) {
  final p = ip.split('.').map(int.parse).toList();
  return p[0] == 10 ||
      (p[0] == 172 && p[1] >= 16 && p[1] <= 31) ||
      (p[0] == 192 && p[1] == 168);
}

/// IP terakhir dulu, lalu seluruh /24 dari tiap alamat sendiri.
/// Tidak menganggap gateway selalu .1.
List<String> candidates(List<String> ownIps, {String? lastIp}) {
  final result = <String>{?lastIp};
  for (final own in ownIps.where(isPrivate)) {
    final prefix = own.substring(0, own.lastIndexOf('.'));
    for (var host = 1; host < 255; host++) {
      final ip = '$prefix.$host';
      if (ip != own) result.add(ip);
    }
  }
  return result.toList();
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

Future<Socket?> findDriver(int port, {String? lastIp}) async {
  final list = candidates(await ownAddresses(), lastIp: lastIp);
  const batch = 32;
  for (var start = 0; start < list.length; start += batch) {
    final sockets = await Future.wait([
      for (final ip in list.skip(start).take(batch))
        Socket.connect(
          ip,
          port,
          timeout: const Duration(milliseconds: 600),
        ).then<Socket?>((s) => s, onError: (_) => null),
    ]);
    final found = sockets.nonNulls.toList();
    if (found.isNotEmpty) {
      for (final extra in found.skip(1)) {
        extra.destroy();
      }
      return found.first;
    }
  }
  return null;
}
