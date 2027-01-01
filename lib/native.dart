import 'dart:io';

import 'package:flutter/services.dart';

// Bagian khusus Android (lihat MainActivity.kt). Di iOS tidak melakukan apa-apa.
const _channel = MethodChannel('ht/native');

/// Minta izin. Mengembalikan false kalau mikrofon ditolak.
Future<bool> prepareAndroid() async =>
    !Platform.isAndroid ||
    (await _channel.invokeMethod<bool>('requestPermissions') ?? false);

/// Nama HP yang tampil di HP lain.
Future<String> deviceName() async {
  if (Platform.isAndroid) {
    return await _channel.invokeMethod<String>('deviceName') ?? 'Android';
  }
  final host = Platform.localHostname;
  return host.isEmpty || host == 'localhost' ? 'iPhone' : host;
}

Future<void> startAndroidService() async {
  if (Platform.isAndroid) await _channel.invokeMethod<void>('start');
}

Future<void> stopAndroidService() async {
  if (Platform.isAndroid) await _channel.invokeMethod<void>('stop');
}
