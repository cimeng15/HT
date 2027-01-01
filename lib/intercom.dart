import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'discovery.dart';
import 'native.dart';
import 'signaling.dart';

/// Driver = server dan pembuat offer. Penumpang = klien.
/// Koneksi WebRTC lama dipertahankan sampai yang baru tersambung.
class Intercom extends ChangeNotifier {
  String status = 'Berhenti';
  bool running = false;
  bool muted = false;
  bool speaker = false;

  MediaStream? _mic;
  ServerSocket? _server;
  Link? _link;
  RTCPeerConnection? _peer; // yang sedang dinegosiasikan atau aktif
  RTCPeerConnection? _previous; // tetap hidup sampai _peer tersambung
  final _pendingCandidates = <RTCIceCandidate>[];
  bool _remoteSet = false;
  String? _lastIp;
  int _session = 0; // naik tiap start/stop, supaya loop lama berhenti
  Future<void> _queue = Future.value();

  Future<void> start({required bool driver}) async {
    if (running) return;
    running = true;
    final session = ++_session;
    try {
      if (!await prepareAndroid()) throw 'izin mikrofon ditolak';
      final mic = await navigator.mediaDevices.getUserMedia({'audio': true});
      if (session != _session) {
        await mic.dispose(); // sudah dihentikan selagi menunggu
        return;
      }
      _mic = mic;
      _applyMute();
      await startAndroidService(bindWifi: !driver);
      if (driver) {
        await _serve(session);
      } else {
        unawaited(_connectLoop(session));
      }
    } catch (e) {
      await stop();
      _setStatus('Gagal: $e');
    }
  }

  Future<void> stop() async {
    running = false;
    _session++;
    await _server?.close();
    _server = null;
    _link?.close();
    _link = null;
    await _peer?.close();
    await _previous?.close();
    _peer = _previous = null;
    for (final track in _mic?.getTracks() ?? <MediaStreamTrack>[]) {
      await track.stop();
    }
    await _mic?.dispose();
    _mic = null;
    await stopAndroidService();
    _setStatus('Berhenti');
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

  void _applyMute() {
    for (final track in _mic?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      track.enabled = !muted;
    }
  }

  void _setStatus(String value) {
    status = value;
    notifyListeners();
  }

  Future<void> _serve(int session) async {
    _server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    _setStatus('Menunggu penumpang');
    _server!.listen((socket) {
      if (session != _session) return socket.destroy();
      final link = _attach(socket, session);
      _enqueue(session, () async {
        final peer = await _newPeer(link);
        final offer = await peer.createOffer();
        await peer.setLocalDescription(offer);
        link.send({'type': 'offer', 'sdp': offer.sdp});
      });
    });
  }

  Future<void> _connectLoop(int session) async {
    while (session == _session) {
      _setStatus('Mencari HP driver');
      try {
        final socket = await findDriver(port, lastIp: _lastIp);
        if (session != _session) {
          socket?.destroy();
          return;
        }
        if (socket != null) {
          _lastIp = socket.remoteAddress.address;
          final done = Completer<void>();
          _attach(socket, session, onClosed: done.complete);
          await done.future;
        }
      } catch (e) {
        debugPrint('Sambungan gagal: $e');
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
  }

  Link _attach(Socket socket, int session, {VoidCallback? onClosed}) {
    _link?.close();
    final link = _link = Link(socket);
    link.messages.listen(
      (m) => _enqueue(session, () => _handle(link, m)),
      onDone: () {
        if (session == _session && identical(link, _link)) {
          _setStatus('Sambungan putus, menyambung ulang');
        }
        onClosed?.call();
      },
    );
    return link;
  }

  /// Pesan signaling diproses berurutan.
  void _enqueue(int session, Future<void> Function() job) {
    _queue = _queue.then((_) async {
      if (session != _session) return;
      try {
        await job();
      } catch (e) {
        debugPrint('Signaling: $e');
        _link?.close();
      }
    });
  }

  Future<void> _handle(Link link, Map<String, dynamic> m) async {
    if (!identical(link, _link)) return;
    switch (m['type']) {
      case 'offer':
        final peer = await _newPeer(link);
        await _setRemote(peer, m['sdp'] as String, 'offer');
        final answer = await peer.createAnswer();
        await peer.setLocalDescription(answer);
        link.send({'type': 'answer', 'sdp': answer.sdp});
      case 'answer':
        await _setRemote(_peer!, m['sdp'] as String, 'answer');
      case 'candidate':
        final candidate = RTCIceCandidate(
          m['candidate'] as String?,
          m['sdpMid'] as String?,
          m['sdpMLineIndex'] as int?,
        );
        if (_remoteSet) {
          await _peer!.addCandidate(candidate);
        } else {
          _pendingCandidates.add(candidate);
        }
    }
  }

  Future<void> _setRemote(
    RTCPeerConnection peer,
    String sdp,
    String type,
  ) async {
    await peer.setRemoteDescription(RTCSessionDescription(sdp, type));
    _remoteSet = true;
    for (final c in _pendingCandidates) {
      await peer.addCandidate(c);
    }
    _pendingCandidates.clear();
  }

  Future<RTCPeerConnection> _newPeer(Link link) async {
    // Simpan satu koneksi lama yang masih bersuara, buang sisanya.
    final current = _peer;
    if (current != null) {
      final state = current.connectionState;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected ||
          state == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        await _previous?.close();
        _previous = current;
      } else {
        await current.close();
      }
    }
    _pendingCandidates.clear();
    _remoteSet = false;

    final peer = _peer = await createPeerConnection({'iceServers': []});
    peer.onIceCandidate = (c) => link.send({
      'type': 'candidate',
      'candidate': c.candidate,
      'sdpMid': c.sdpMid,
      'sdpMLineIndex': c.sdpMLineIndex,
    });
    peer.onConnectionState = (state) {
      if (!identical(peer, _peer)) return;
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _previous?.close();
        _previous = null;
        _setStatus('Tersambung');
      } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _setStatus('Suara gagal tersambung');
        link.close(); // penumpang akan mencoba lagi
      }
    };
    for (final track in _mic!.getAudioTracks()) {
      await peer.addTrack(track, _mic!);
    }
    return peer;
  }
}
