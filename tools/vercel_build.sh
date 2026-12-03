#!/usr/bin/env bash
# Build de la version Web sur Vercel (appelé par vercel.json, buildCommand).
# L'image de build Vercel n'a pas Flutter : on clone le SDK (version figée,
# identique à celle utilisée en local) puis on construit build/web.
set -euo pipefail

FLUTTER_VERSION="3.41.9"
FLUTTER_DIR="${HOME}/flutter-${FLUTTER_VERSION}"

if [ ! -x "${FLUTTER_DIR}/bin/flutter" ]; then
  git clone --depth 1 --branch "${FLUTTER_VERSION}" \
    https://github.com/flutter/flutter.git "${FLUTTER_DIR}"
fi
export PATH="${FLUTTER_DIR}/bin:${PATH}"

flutter config --no-analytics >/dev/null
flutter --version
flutter pub get
flutter build web --release
