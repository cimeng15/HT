import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ht/signaling.dart';

void main() {
  test('pesan sampai dan putus terdeteksi', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final accepted = server.first;
    final client = Link(
      await Socket.connect(InternetAddress.loopbackIPv4, server.port),
    );
    final driver = Link(await accepted);
    final received = driver.messages.toList();

    client.send({'type': 'offer', 'sdp': 'a\r\nb'});
    await Future<void>.delayed(const Duration(milliseconds: 200));
    client.close();

    expect(await received, [
      {'type': 'offer', 'sdp': 'a\r\nb'},
    ]);
    await server.close();
  });
}
