import 'dart:io';

import 'package:flutter/services.dart';

// Bagian khusus Android (lihat MainActivity.kt). Di iOS tidak melakukan apa-apa.
const _channel = MethodChannel('ht/native');

/// Minta izin. Mengembalikan false kalau mikrofon ditolak.
Future<bool> prepareAndroid() async =>
    !Platform.isAndroid ||
    (await _channel.invokeMethod<bool>('requestPermissions') ?? false);

/// [bindWifi] hanya untuk HP penumpang.
Future<void> startAndroidService({required bool bindWifi}) async {
  if (Platform.isAndroid) {
    await _channel.invokeMethod<void>('start', {'bindWifi': bindWifi});
  }
}

Future<void> stopAndroidService() async {
  if (Platform.isAndroid) await _channel.invokeMethod<void>('stop');
}
