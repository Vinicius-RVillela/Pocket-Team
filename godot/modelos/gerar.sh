#!/bin/sh
# Refaz ../arte/pecas.bin no Blender. PACOTES é a pasta com kaykit/, restaurante/, floresta/, kenney/ e impressora/ abertos.
set -eu
cd "$(dirname "$0")"
blender -b --factory-startup --python-exit-code 1 -P pecas.py -- "$PWD/../arte/pecas.bin" "$PWD/pecas.blend" "${PACOTES:?diga onde estão os pacotes}"
