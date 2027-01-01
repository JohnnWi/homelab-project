#!/usr/bin/env bash
# Fonte unica del controllo "i binari di release non vanno committati",
# condiviso da ci.yml e promotion-gate.yml. Prima il controllo era
# copiato inline nei due workflow e una copia era rimasta indietro
# rispetto all'altra (lezione PR #220): da qui si modifica solo qui.
#
# Eccezione: gli APK degli archivi F-Droid personali in docs/ DEVONO
# essere tracciati (GitHub Pages li serve da li, vedi .gitignore).
# Il divieto resta per ogni altro binario.
set -euo pipefail
tracked="$(git ls-files '*.ipa' '*.apk' '*.aab' | grep -v -e '^docs/fdroid/repo/' -e '^docs/fdroid-beta/repo/' || true)"
if [ -n "$tracked" ]; then
  echo "Release binaries must not be committed:"
  echo "$tracked"
  exit 1
fi
echo "OK: nessun binario di release tracciato fuori dagli archivi F-Droid."
