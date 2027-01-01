import 'package:flutter_test/flutter_test.dart';
import 'package:ht/discovery.dart';

void main() {
  test('IP terakhir dicoba paling dulu, tanpa alamat sendiri', () {
    final list = candidates(['172.20.10.3'], lastIp: '172.20.10.1');
    expect(list.first, '172.20.10.1');
    expect(list, isNot(contains('172.20.10.3')));
    expect(list.length, 253);
  });

  test('alamat publik tidak dipindai', () {
    expect(candidates(['100.64.1.2', '8.8.8.8']), isEmpty);
  });
}
