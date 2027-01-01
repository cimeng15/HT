// Pindah ke material_ui menyusul.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'intercom.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Mode komunikasi, supaya mic headset Bluetooth terpakai.
  await WebRTC.initialize(
    options: {
      'androidAudioConfiguration': AndroidAudioConfiguration.communication
          .toMap(),
    },
  );
  // Hanya berpengaruh di iOS.
  await Helper.setAppleAudioConfiguration(
    AppleAudioConfiguration(
      appleAudioCategory: AppleAudioCategory.playAndRecord,
      appleAudioMode: AppleAudioMode.voiceChat,
      appleAudioCategoryOptions: {
        AppleAudioCategoryOption.allowBluetooth,
        AppleAudioCategoryOption.mixWithOthers,
      },
    ),
  );
  runApp(
    MaterialApp(
      title: 'HT',
      theme: ThemeData(colorSchemeSeed: Colors.orange),
      home: const HomePage(),
    ),
  );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final intercom = Intercom();

  @override
  void dispose() {
    intercom.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('HT')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ListenableBuilder(
            listenable: intercom,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  intercom.status,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 24),
                if (!intercom.running) ...[
                  _button('Driver', () => intercom.start(driver: true)),
                  const SizedBox(height: 16),
                  _button('Penumpang', () => intercom.start(driver: false)),
                ] else ...[
                  Expanded(
                    child: FilledButton(
                      onPressed: intercom.toggleMute,
                      child: Text(
                        intercom.muted ? 'BISU' : 'MIC AKTIF',
                        style: const TextStyle(fontSize: 36),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _button(
                    intercom.speaker ? 'Speaker: nyala' : 'Speaker: mati',
                    intercom.toggleSpeaker,
                  ),
                  const SizedBox(height: 16),
                  _button('Berhenti', intercom.stop),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _button(String label, VoidCallback onPressed) => SizedBox(
    height: 72,
    child: FilledButton.tonal(
      onPressed: onPressed,
      child: Text(label, style: const TextStyle(fontSize: 22)),
    ),
  );
}
