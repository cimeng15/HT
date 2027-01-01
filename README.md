# HT

Interkom motor driver dan penumpang lewat hotspot HP, tanpa internet.

## Menyiapkan

```bash
bash tools/patch_webrtc.sh
flutter pub get
```

Flutter dikunci di 3.50.4. Build APK dan IPA tanpa tanda tangan lewat GitHub Actions.

## Memakai

1. Nyalakan hotspot di satu HP, sambungkan HP lain (atau pakai WiFi yang sama).
2. Buka HT di kedua HP, ketuk ikon HP lain, lalu pilih Terima di HP itu.
3. Berikutnya cukup buka HT, tersambung sendiri.

"Lupakan perangkat" ada di menu kanan atas. Lakukan di kedua HP sebelum memasangkan ulang.
