import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'discovery.dart';
import 'native.dart';
import 'pairing.dart';
import 'signaling.dart';

/// Permintaan pairing dari HP lain yang menunggu jawaban pengguna.
class PairRequest {
  PairRequest(this.link, this.device);

  final Link link;
  final Device device;
}

/// Tiap HP mendengarkan sekaligus mencari. Sesudah dipasangkan, HP yang
/// memulai pairing selalu yang menyambung (klien), yang lain menerima
/// (server, sekaligus pembuat offer WebRTC).
/// Koneksi WebRTC lama dipertahankan sampai yang baru tersambung.
class Intercom extends ChangeNotifier {
  String status = 'Berhenti';
  bool running = false;
  bool muted = false;
  bool speaker = false;
  bool connected = false;
  Peer? peer; // pasangan tersimpan
  List<Device> devices = [];
  PairRequest? request;
  String? pairingWith; // id HP yang sedang diminta pairing

  String _id = '';
  String _name = 'HP';
  MediaStream? _mic;
  ServerSocket? _server;
  Link? _link;
  RTCPeerConnection? _pc; // yang sedang dinegosiasikan atau aktif
  RTCPeerConnection? _previous; // tetap hidup sampai _pc tersambung
  final _everConnected = <RTCPeerConnection>{};
  final _pendingCandidates = <RTCIceCandidate>[];
  bool _remoteSet = false;
  int _session = 0; // naik tiap start/stop, supaya loop lama berhenti
  Future<void> _queue = Future.value();
  DateTime _retryAfter = DateTime(0); // jeda sesudah ditolak

  Future<void> start() async {
    if (running) return;
    running = true;
    final session = ++_session;
    _setStatus('Menyiapkan');
    try {
      _id = await loadId();
      peer = await loadPeer();
      if (!await prepareAndroid()) throw 'izin mikrofon ditolak';
      _name = await deviceName();
      final mic = await navigator.mediaDevices.getUserMedia({'audio': true});
      if (session != _session) {
        await mic.dispose(); // sudah dihentikan selagi menunggu
        return;
      }
      _mic = mic;
      _applyMute();
      await startAndroidService();
      final server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
      if (session != _session) {
        await server.close();
        return;
      }
      _server = server..listen((s) => _accept(s, session));
      unawaited(_loop(session));
    } catch (e) {
      await stop();
      _setStatus('Gagal: $e');
    }
  }

  Future<void> stop() async {
    running = false;
    connected = false;
    _session++;
    await _server?.close();
    _server = null;
    request?.link.close();
    request = null;
    pairingWith = null;
    devices = [];
    await _closeAudioLinks();
    for (final track in _mic?.getTracks() ?? <MediaStreamTrack>[]) {
      await track.stop();
    }
    await _mic?.dispose();
    _mic = null;
    await stopAndroidService();
    _setStatus('Berhenti');
  }

  /// Lupakan pasangan dan kembali ke layar deteksi.
  Future<void> forget() async {
    peer = null;
    await savePeer(null);
    await _closeAudioLinks();
    devices = [];
    _setStatus('Mencari perangkat');
  }

  void toggleMute() {
    muted = !muted;
    _applyMute();
    notifyListeners();
  }

  Future<void> toggleSpeaker() async {
    speaker = !speaker;
    await Helper.setSpeakerphoneOn(speaker);
    notifyListeners();
  }

  /// Ketuk ikon perangkat: minta pairing.
  Future<void> pair(Device device) async {
    if (pairingWith != null || !running) return;
    pairingWith = device.id;
    _setStatus('Menunggu ${device.name} menerima');
    if (!await _connect(device, _session)) {
      pairingWith = null;
      _setStatus('Tidak bisa menghubungi ${device.name}');
    }
  }

  /// Jawaban pengguna atas permintaan pairing.
  Future<void> answer(bool accepted) async {
    final r = request;
    if (r == null) return;
    request = null;
    if (!accepted) {
      r.link.send({'type': 'rejected'});
      notifyListeners();
      return;
    }
    final paired = Peer(
      id: r.device.id,
      name: r.device.name,
      platform: r.device.platform,
      token: randomHex(),
      dial: false,
    );
    peer = paired;
    await savePeer(paired);
    _serve(r.link, _session, {'type': 'paired', 'token': paired.token});
  }

  Map<String, dynamic> _identity(String type) => {
    'type': type,
    'id': _id,
    'name': _name,
    'platform': Platform.operatingSystem,
  };

  void _applyMute() {
    for (final track in _mic?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      track.enabled = !muted;
    }
  }

  void _setStatus(String value) {
    status = value;
    notifyListeners();
  }

  Future<void> _closeAudioLinks() async {
    final link = _link;
    _link = null;
    link?.close();
    connected = false;
    final old = [_pc, _previous];
    _pc = _previous = null;
    _everConnected.clear();
    for (final pc in old) {
      await pc?.close();
    }
  }

  /// Selagi belum tersambung: cari perangkat atau hubungi pasangan.
  Future<void> _loop(int session) async {
    while (session == _session) {
      var wait = const Duration(seconds: 1);
      try {
        final paired = peer;
        if (_link == null && pairingWith == null && request == null) {
          if (paired == null) {
            if (status == 'Menyiapkan') _setStatus('Mencari perangkat');
            final found = await scan(port, ownId: _id);
            if (session != _session) return;
            devices = found;
            notifyListeners();
            wait = const Duration(seconds: 2);
          } else if (paired.dial && DateTime.now().isAfter(_retryAfter)) {
            _setStatus('Mencari ${paired.name}');
            final device = await _find(paired);
            if (session != _session) return;
            if (device != null && identical(peer, paired)) {
              await _connect(device, session);
            }
          } else if (!paired.dial) {
            _setStatus('Menunggu ${paired.name}');
          }
        }
      } catch (e) {
        debugPrint('Pencarian gagal: $e');
      }
      await Future<void>.delayed(wait);
    }
  }

  /// IP terakhir dulu, lalu pindai.
  Future<Device?> _find(Peer paired) async {
    final last = paired.lastIp;
    if (last != null) {
      final device = await probe(last, port);
      if (device?.id == paired.id) return device;
    }
    for (final device in await scan(port, ownId: _id)) {
      if (device.id == paired.id) return device;
    }
    return null;
  }

  /// Sisi klien.
  Future<bool> _connect(Device device, int session) async {
    final Socket socket;
    try {
      socket = await Socket.connect(
        device.ip,
        port,
        timeout: const Duration(seconds: 3),
      );
    } catch (_) {
      return false;
    }
    if (session != _session) {
      socket.destroy();
      return false;
    }
    final link = Link(socket);
    _link = link;
    link.messages.listen(
      (m) => _enqueue(session, () => _handleAsClient(link, device, m)),
      onDone: () {
        if (pairingWith == device.id) pairingWith = null;
        _lost(link, session);
      },
    );
    final paired = peer;
    link.send({
      ..._identity('hello'),
      if (paired?.id == device.id) 'token': paired!.token,
    });
    return true;
  }

  Future<void> _handleAsClient(
    Link link,
    Device device,
    Map<String, dynamic> m,
  ) async {
    if (!identical(link, _link)) return;
    switch (m['type']) {
      case 'paired':
        pairingWith = null;
        peer = Peer(
          id: device.id,
          name: device.name,
          platform: device.platform,
          token: m['token'] as String,
          dial: true,
          lastIp: device.ip,
        );
        await savePeer(peer);
        _setStatus('Menyambungkan suara');
      case 'welcome':
        pairingWith = null;
        peer?.lastIp = device.ip;
        await savePeer(peer);
        _setStatus('Menyambungkan suara');
      case 'rejected':
        pairingWith = null;
        _retryAfter = DateTime.now().add(const Duration(seconds: 20));
        _link = null;
        link.close();
        _setStatus('${device.name} menolak');
      default:
        await _handleSignal(link, m);
    }
  }

  /// Sisi server: pesan pertama menentukan tujuan sambungan.
  void _accept(Socket socket, int session) {
    if (session != _session) return socket.destroy();
    final link = Link(socket);
    link.messages.listen(
      (m) {
        switch (m['type']) {
          case 'who':
            link.send(_identity('iam'));
          case 'hello':
            _hello(link, socket, m, session);
          default:
            if (identical(link, _link)) {
              _enqueue(session, () => _handleSignal(link, m));
            }
        }
      },
      onDone: () {
        if (identical(request?.link, link)) {
          request = null;
          notifyListeners();
        }
        _lost(link, session);
      },
    );
  }

  void _hello(Link link, Socket socket, Map<String, dynamic> m, int session) {
    final id = m['id'];
    final name = m['name'];
    final platform = m['platform'];
    if (id is! String || name is! String || platform is! String) return;
    final verdict = judge(
      id: id,
      token: m['token'] as String?,
      paired: peer,
      busy: connected || request != null || pairingWith != null,
    );
    switch (verdict) {
      case Verdict.accept:
        _serve(link, session, {'type': 'welcome'});
      case Verdict.ask:
        final ip = socket.remoteAddress.address;
        request = PairRequest(
          link,
          Device(id: id, name: name, platform: platform, ip: ip),
        );
        notifyListeners();
      case Verdict.reject:
        link.send({'type': 'rejected'});
    }
  }

  /// Pakai [link] untuk suara: balas lalu kirim offer.
  void _serve(Link link, int session, Map<String, dynamic> reply) {
    final old = _link;
    _link = link;
    old?.close();
    _setStatus('Menyambungkan suara');
    _enqueue(session, () async {
      link.send(reply);
      final pc = await _newPeerConnection(link);
      final offer = await pc.createOffer();
      await pc.setLocalDescription(offer);
      link.send({'type': 'offer', 'sdp': offer.sdp});
    });
  }

  void _lost(Link link, int session) {
    if (session != _session || !identical(link, _link)) return;
    _link = null;
    connected = false;
    _setStatus('Sambungan putus, menyambung ulang');
  }

  /// Pesan signaling diproses berurutan.
  void _enqueue(int session, Future<void> Function() job) {
    _queue = _queue.then((_) async {
      if (session != _session) return;
      try {
        await job();
      } catch (e) {
        debugPrint('Signaling: $e');
        final link = _link;
        if (link != null) {
          link.close();
          _lost(link, session);
        }
      }
    });
  }

  Future<void> _handleSignal(Link link, Map<String, dynamic> m) async {
    if (!identical(link, _link)) return;
    switch (m['type']) {
      case 'offer':
        final pc = await _newPeerConnection(link);
        await _setRemote(pc, m['sdp'] as String, 'offer');
        final answer = await pc.createAnswer();
        await pc.setLocalDescription(answer);
        link.send({'type': 'answer', 'sdp': answer.sdp});
      case 'answer':
        await _setRemote(_pc!, m['sdp'] as String, 'answer');
      case 'candidate':
        final candidate = RTCIceCandidate(
          m['candidate'] as String?,
          m['sdpMid'] as String?,
          m['sdpMLineIndex'] as int?,
        );
        if (_remoteSet) {
          await _pc!.addCandidate(candidate);
        } else {
          _pendingCandidates.add(candidate);
        }
    }
  }

  Future<void> _setRemote(RTCPeerConnection pc, String sdp, String type) async {
    await pc.setRemoteDescription(RTCSessionDescription(sdp, type));
    _remoteSet = true;
    for (final c in _pendingCandidates) {
      await pc.addCandidate(c);
    }
    _pendingCandidates.clear();
  }

  Future<RTCPeerConnection> _newPeerConnection(Link link) async {
    // Simpan satu koneksi lama yang pernah bersuara, supaya audio tidak
    // berhenti total (iOS bisa menidurkan aplikasi). Sisanya dibuang.
    final current = _pc;
    if (current != null) {
      if (_everConnected.contains(current)) {
        final older = _previous;
        _previous = current;
        _everConnected.remove(older);
        await older?.close();
      } else {
        await current.close();
      }
    }
    _pendingCandidates.clear();
    _remoteSet = false;

    final pc = _pc = await createPeerConnection({'iceServers': []});
    pc.onIceCandidate = (c) => link.send({
      'type': 'candidate',
      'candidate': c.candidate,
      'sdpMid': c.sdpMid,
      'sdpMLineIndex': c.sdpMLineIndex,
    });
    pc.onConnectionState = (state) {
      if (!identical(pc, _pc)) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _everConnected.add(pc);
        final older = _previous;
        _previous = null;
        _everConnected.remove(older);
        older?.close();
        connected = true;
        _setStatus('Tersambung');
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        connected = false;
        link.close();
        _lost(link, _session);
        _setStatus('Suara gagal tersambung');
      }
    };
    for (final track in _mic!.getAudioTracks()) {
      await pc.addTrack(track, _mic!);
    }
    return pc;
  }
}
