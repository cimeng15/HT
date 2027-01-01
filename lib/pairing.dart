import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

/// HP lain yang terlihat di jaringan.
class Device {
  const Device({
    required this.id,
    required this.name,
    required this.platform,
    required this.ip,
  });

  final String id;
  final String name;
  final String platform;
  final String ip;
}

/// HP yang sudah dipasangkan. [dial] = HP ini yang memulai sambungan.
class Peer {
  Peer({
    required this.id,
    required this.name,
    required this.platform,
    required this.token,
    required this.dial,
    this.lastIp,
  });

  factory Peer.fromJson(Map<String, dynamic> j) => Peer(
    id: j['id'] as String,
    name: j['name'] as String,
    platform: j['platform'] as String,
    token: j['token'] as String,
    dial: j['dial'] as bool,
    lastIp: j['lastIp'] as String?,
  );

  final String id;
  final String name;
  final String platform;
  final String token;
  final bool dial;
  String? lastIp;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'platform': platform,
    'token': token,
    'dial': dial,
    'lastIp': lastIp,
  };
}

enum Verdict { accept, ask, reject }

/// Keputusan untuk sambungan masuk. [busy] = sedang tersambung atau
/// sedang menunggu jawaban pengguna.
Verdict judge({
  required String id,
  required String? token,
  required Peer? paired,
  required bool busy,
}) {
  if (paired != null && paired.id == id && paired.token == token) {
    return Verdict.accept;
  }
  return busy ? Verdict.reject : Verdict.ask;
}

String randomHex([int bytes = 16]) {
  final random = Random.secure();
  return [
    for (var i = 0; i < bytes; i++)
      random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

const _idKey = 'id';
const _peerKey = 'peer';

Future<String> loadId() async {
  final prefs = await SharedPreferences.getInstance();
  var id = prefs.getString(_idKey);
  if (id == null) {
    id = randomHex();
    await prefs.setString(_idKey, id);
  }
  return id;
}

Future<Peer?> loadPeer() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString(_peerKey);
  if (raw == null) return null;
  return Peer.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}

Future<void> savePeer(Peer? peer) async {
  final prefs = await SharedPreferences.getInstance();
  if (peer == null) {
    await prefs.remove(_peerKey);
  } else {
    await prefs.setString(_peerKey, jsonEncode(peer.toJson()));
  }
}
