import 'dart:async';
import 'dart:convert';
import 'dart:io';

const port = 47800;
const pingInterval = Duration(seconds: 2);
const pingTimeout = Duration(seconds: 7);

/// Satu sambungan signaling: pesan JSON per baris, dengan ping berkala.
class Link {
  Link(this._socket) {
    _socket.setOption(SocketOption.tcpNoDelay, true);
    _sub = _socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_onLine, onError: (_) => close(), onDone: close);
    // Error tulis muncul di `done`; tanpa ini jadi unhandled exception.
    _socket.done.then((_) {}, onError: (_) => close());
    _ping = Timer.periodic(pingInterval, (_) => send({'type': 'ping'}));
    _resetWatchdog();
  }

  final Socket _socket;
  final _messages = StreamController<Map<String, dynamic>>();
  late final StreamSubscription<String> _sub;
  late final Timer _ping;
  Timer? _watchdog;
  bool _closed = false;

  /// Selesai saat sambungan putus.
  Stream<Map<String, dynamic>> get messages => _messages.stream;

  void send(Map<String, dynamic> message) {
    if (!_closed) _socket.write('${jsonEncode(message)}\n');
  }

  void _onLine(String line) {
    _resetWatchdog();
    final Object? data;
    try {
      data = jsonDecode(line);
    } on FormatException {
      return;
    }
    if (data is Map<String, dynamic> && data['type'] != 'ping') {
      _messages.add(data);
    }
  }

  void _resetWatchdog() {
    _watchdog?.cancel();
    _watchdog = Timer(pingTimeout, close);
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _ping.cancel();
    _watchdog?.cancel();
    _sub.cancel();
    _socket.destroy();
    _messages.close();
  }
}
