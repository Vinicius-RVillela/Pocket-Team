#!/bin/sh
# Baixa o Piper (programa de voz, licença GPL-3) e quatro vozes, para o programa ler as
# respostas em voz alta neste computador. Nada do que é lido sai daqui. Para remover:
# apague a pasta que ele mostra no fim.
set -eu
pasta=${POCKET_VOZES:-${XDG_DATA_HOME:-$HOME/.local/share}/pocket-team-vozes}
mkdir -p "$pasta"
[ -x "$pasta/bin/piper" ] || { python3 -m venv "$pasta" && "$pasta/bin/pip" install --quiet piper-tts; }
base=https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0
for v in pt/pt_BR/faber/medium/pt_BR-faber-medium pt/pt_BR/cadu/medium/pt_BR-cadu-medium \
  en/en_US/amy/medium/en_US-amy-medium en/en_US/ryan/medium/en_US-ryan-medium; do
  n=${v##*/}
  for f in "$n.onnx.json" "$n.onnx"; do
    [ -f "$pasta/$f" ] && continue
    curl -fL --progress-bar -o "$pasta/$f.parte" "$base/${v%/*}/$f"
    mv "$pasta/$f.parte" "$pasta/$f"
  done
done
echo "Pronto: as vozes estão em $pasta."
