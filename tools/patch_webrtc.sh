#!/usr/bin/env bash
# Ambil flutter_webrtc v1.8.0 ke third_party/ lalu matikan network monitor,
# supaya WebRTC mengenali jaringan hotspot.
set -euo pipefail
cd "$(dirname "$0")/.."

TAG=v1.8.0
COMMIT=5c2122561cebb82e10bc4948d5a2e232652e7a84
DIR=third_party/flutter_webrtc
JAVA=$DIR/android/src/main/java/com/cloudwebrtc/webrtc/MethodCallHandlerImpl.java
OBJC=$DIR/common/darwin/Classes/FlutterWebRTCPlugin.m

rm -rf "$DIR"
git clone --quiet --depth 1 --branch "$TAG" https://github.com/flutter-webrtc/flutter-webrtc.git "$DIR"
[ "$(git -C "$DIR" rev-parse HEAD)" = "$COMMIT" ] || { echo "Commit tag $TAG berubah" >&2; exit 1; }

# sisipkan <file> <after|before> <jangkar> <baris>
sisipkan() {
  awk -v pos="$2" -v anchor="$3" -v line="$4" '
    index($0, anchor) {
      n++
      match($0, /^[ \t]*/); indent = substr($0, 1, RLENGTH)
      if (pos == "before") print indent line
      print
      if (pos == "after") print indent line
      next
    }
    { print }
    END { if (n != 1) exit 1 }
  ' "$1" > "$1.tmp" || { echo "Jangkar tidak ditemukan tepat sekali di $1" >&2; exit 1; }
  mv "$1.tmp" "$1"
}

sisipkan "$JAVA" after "options.networkIgnoreMask = networkIgnoreMask;" "options.disableNetworkMonitor = true;"
sisipkan "$OBJC" before "[_peerConnectionFactory setOptions: options];" "options.disableNetworkMonitor = YES;"
echo "flutter_webrtc $TAG sudah di-patch."
