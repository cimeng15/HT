import 'package:flutter_webrtc/flutter_webrtc.dart';
// Pindah ke material_ui menyusul.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'home.dart';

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
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
      ),
      home: const HomePage(),
    ),
  );
}
