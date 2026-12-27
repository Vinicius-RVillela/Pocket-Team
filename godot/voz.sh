#!/bin/sh
# Baixa o modelo que transforma a fala em texto (Whisper "small", 190 MB, licença MIT).
# Ele fica neste computador, e a fala nunca sai daqui.
set -eu
pasta=${EQUIPE_CLAUDIO_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/equipe-claudio}/voz
nome=ggml-small-q5_1.bin
soma=ae85e4a935d7a567bd102fe55afc16bb595bdb618e11b2fc7591bc08120411bb
mkdir -p "$pasta"
if [ -f "$pasta/$nome" ]; then echo "O modelo já está em $pasta."; exit 0; fi
# Só ganha o nome definitivo depois de conferido; uma sobra é sobrescrita na próxima vez.
curl -fL --progress-bar -o "$pasta/$nome.parte" "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/$nome"
if ! echo "$soma  $pasta/$nome.parte" | sha256sum -c --quiet -; then
  echo "O arquivo chegou diferente do esperado e não vai ser usado. Tente de novo." >&2
  exit 1
fi
mv "$pasta/$nome.parte" "$pasta/$nome"
echo "Pronto: o modelo está em $pasta."
if ! command -v whisper-cli >/dev/null; then
  como="sudo pacman -S whisper-cpp"
  [ ! -e /etc/debian_version ] || como="compile o whisper.cpp (https://github.com/ggml-org/whisper.cpp)"
  echo "Falta ainda o programa whisper-cli: $como"
fi
