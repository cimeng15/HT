# HT

Interkom motor driver dan penumpang lewat hotspot HP, tanpa internet.

## Menyiapkan

```bash
bash tools/patch_webrtc.sh
flutter pub get
```

Flutter dikunci di 3.50.4. Build APK dan IPA tanpa tanda tangan lewat GitHub Actions.

## Uji Tahap 1 (dua HP Android)

1. HP driver: nyalakan hotspot, buka HT, pilih Driver.
2. HP penumpang: sambung ke hotspot itu, buka HT, pilih Penumpang.

Belum ada pairing: siapa pun di hotspot yang membuka HT bisa tersambung.
