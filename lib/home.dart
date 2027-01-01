import 'dart:math';

// Pindah ke material_ui menyusul.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'intercom.dart';
import 'pairing.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final intercom = Intercom();

  @override
  void initState() {
    super.initState();
    // Langsung aktif, supaya pasangan tersambung otomatis.
    intercom.start();
  }

  @override
  void dispose() {
    intercom.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: intercom,
      builder: (context, _) => Scaffold(
        appBar: AppBar(
          title: const Text('HT'),
          actions: [
            if (intercom.peer != null)
              PopupMenuButton<void>(
                itemBuilder: (_) => [
                  PopupMenuItem(
                    onTap: intercom.forget,
                    child: const Text('Lupakan perangkat'),
                  ),
                ],
              ),
            if (intercom.running)
              IconButton(
                tooltip: 'Berhenti',
                icon: const Icon(Icons.power_settings_new),
                onPressed: intercom.stop,
              ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  intercom.status,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                if (intercom.request != null) _requestCard(),
                Expanded(child: _body()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (!intercom.running) {
      return Center(
        child: FilledButton.icon(
          onPressed: intercom.start,
          icon: const Icon(Icons.play_arrow),
          label: const Text('Mulai'),
        ),
      );
    }
    final peer = intercom.peer;
    return peer == null ? _radar() : _call(peer);
  }

  Widget _requestCard() {
    final device = intercom.request!.device;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(
              '${device.name} ingin terhubung',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                OutlinedButton(
                  onPressed: () => intercom.answer(false),
                  child: const Text('Tolak'),
                ),
                FilledButton(
                  onPressed: () => intercom.answer(true),
                  child: const Text('Terima'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Layar deteksi: HP sendiri di tengah, HP lain mengelilinginya.
  Widget _radar() {
    final color = Theme.of(context).colorScheme.primary;
    return LayoutBuilder(
      builder: (context, box) {
        final size = min(box.maxWidth, box.maxHeight);
        final radius = size * 0.34;
        final count = intercom.devices.length;
        return Center(
          child: SizedBox.square(
            dimension: size,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(child: _Waves(color: color)),
                const CircleAvatar(
                  radius: 32,
                  child: Icon(Icons.person, size: 36),
                ),
                for (var i = 0; i < count; i++)
                  Transform.translate(
                    offset: Offset.fromDirection(
                      -pi / 2 + 2 * pi * i / count,
                      radius,
                    ),
                    child: _deviceIcon(intercom.devices[i]),
                  ),
                if (count == 0)
                  const Positioned(
                    bottom: 0,
                    child: Text(
                      'Buka HT di HP lain pada hotspot atau WiFi yang sama',
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _deviceIcon(Device device) {
    final waiting = intercom.pairingWith == device.id;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => intercom.pair(device),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 32,
              child: waiting
                  ? const CircularProgressIndicator()
                  : Icon(_platformIcon(device.platform), size: 34),
            ),
            const SizedBox(height: 6),
            Text(device.name),
          ],
        ),
      ),
    );
  }

  IconData _platformIcon(String platform) =>
      platform == 'ios' ? Icons.phone_iphone : Icons.phone_android;

  Widget _call(Peer peer) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CircleAvatar(
          radius: 40,
          backgroundColor: intercom.connected
              ? Colors.green.shade700
              : Colors.grey.shade700,
          child: Icon(
            _platformIcon(peer.platform),
            size: 42,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 8),
        Text(peer.name, textAlign: TextAlign.center),
        const SizedBox(height: 20),
        Expanded(
          flex: 2,
          child: _toggle(
            icon: intercom.muted ? Icons.mic_off : Icons.mic,
            label: intercom.muted ? 'MIC MATI' : 'MIC HIDUP',
            color: intercom.muted ? Colors.red.shade800 : Colors.green.shade800,
            onPressed: intercom.toggleMute,
          ),
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _toggle(
            icon: intercom.speaker ? Icons.volume_up : Icons.volume_off,
            label: intercom.speaker ? 'SPEAKER HIDUP' : 'SPEAKER MATI',
            color: intercom.speaker
                ? Colors.green.shade800
                : Colors.blueGrey.shade700,
            onPressed: intercom.toggleSpeaker,
          ),
        ),
      ],
    );
  }

  /// Tombol besar, mudah ditekan dengan sarung tangan.
  Widget _toggle({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onPressed,
  }) {
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      ),
      onPressed: onPressed,
      child: FittedBox(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56),
            Text(label, style: const TextStyle(fontSize: 22)),
          ],
        ),
      ),
    );
  }
}

/// Lingkaran yang melebar, tanda sedang mencari.
class _Waves extends StatefulWidget {
  const _Waves({required this.color});

  final Color color;

  @override
  State<_Waves> createState() => _WavesState();
}

class _WavesState extends State<_Waves> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _WavePainter(_controller, widget.color));
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.progress, this.color) : super(repaint: progress);

  final Animation<double> progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < 3; i++) {
      final t = (progress.value + i / 3) % 1;
      canvas.drawCircle(
        size.center(Offset.zero),
        size.shortestSide / 2 * t,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = color.withValues(alpha: 1 - t),
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.color != color;
}
