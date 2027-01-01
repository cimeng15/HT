import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ht/discovery.dart';
import 'package:ht/pairing.dart';
import 'package:ht/signaling.dart';

void main() {
  test('seluruh /24 dipindai, tanpa alamat sendiri', () {
    final list = candidates(['172.20.10.3']);
    expect(list, isNot(contains('172.20.10.3')));
    expect(list.length, 253);
  });

  test('alamat publik tidak dipindai', () {
    expect(candidates(['100.64.1.2', '8.8.8.8']), isEmpty);
  });

  test('probe mengenali HP lain', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((socket) {
      final link = Link(socket);
      link.messages.listen((m) {
        expect(m, {'type': 'who'});
        link.send({
          'type': 'iam',
          'id': 'a',
          'name': 'HP A',
          'platform': 'android',
        });
      });
    });
    final device = await probe('127.0.0.1', server.port);
    expect(device?.name, 'HP A');
    await server.close();
  });

  test('hanya pasangan dengan token benar yang diterima otomatis', () {
    final paired = Peer(
      id: 'a',
      name: 'HP A',
      platform: 'android',
      token: 'rahasia',
      dial: false,
    );
    Verdict run(String id, String? token, {bool busy = false}) =>
        judge(id: id, token: token, paired: paired, busy: busy);

    expect(run('a', 'rahasia', busy: true), Verdict.accept);
    expect(run('a', 'salah'), Verdict.ask);
    expect(run('b', 'rahasia'), Verdict.ask);
    expect(run('b', null, busy: true), Verdict.reject);
  });

  test('pasangan tersimpan bisa dibaca lagi', () {
    final json =
        jsonDecode(
              jsonEncode(
                Peer(
                  id: 'a',
                  name: 'HP A',
                  platform: 'ios',
                  token: 't',
                  dial: true,
                ).toJson(),
              ),
            )
            as Map<String, dynamic>;
    expect(Peer.fromJson(json).dial, isTrue);
  });
}
