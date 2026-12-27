#!/bin/sh
# Instala o Pocket Team no Debian 13, no Linux Mint 27 e no Ubuntu 26.04 (64 bits).
# Rode como o seu usuário, sem sudo: a senha só é pedida para os pacotes do sistema.
#   ./instalar-debian.sh
set -eu
cd "$(dirname "$(readlink -f "$0")")"

[ -e /etc/debian_version ] || { echo "Este instalador é para Debian, Mint e Ubuntu." >&2; exit 1; }
[ "$(uname -m)" = x86_64 ] || { echo "Só há versão para computadores de 64 bits (x86_64)." >&2; exit 1; }
[ "$(id -u)" != 0 ] || { echo "Rode como o seu usuário, sem sudo." >&2; exit 1; }
# A versão compilada precisa da biblioteca do sistema do Debian 13 ou mais nova.
libc=$(getconf GNU_LIBC_VERSION | cut -d' ' -f2)
[ "$(printf '%s\n' 2.41 "$libc" | sort -V | head -1)" = 2.41 ] ||
  { echo "Este sistema é antigo demais: precisa do Debian 13, do Mint 27 ou do Ubuntu 26.04." >&2; exit 1; }

versao=$(sed -n 's/^version = "\(.*\)"/\1/p' backend/Cargo.toml | head -1)

pacotes="ca-certificates curl unzip zstd python3 git
  libsqlite3-0 libvulkan1 mesa-vulkan-drivers libgl1 libx11-6 libxcursor1 libxinerama1 libxrandr2 libxi6
  libxkbcommon0 libwayland-client0 libwayland-cursor0 libwayland-egl1 libdecor-0-0 libasound2t64 libpulse0
  libfontconfig1 libudev1 libdbus-1-3
  bubblewrap xdg-dbus-proxy xdg-utils xdg-user-dirs poppler-utils ghostscript ffmpeg qrencode
  libnotify-bin pipewire-bin gocryptfs fuse3 iproute2 yt-dlp xterm"
faltam=
for p in $pacotes; do
  [ "$(dpkg-query -W -f='${db:Status-Status}' "$p" 2>/dev/null)" = installed ] || faltam="$faltam $p"
done
if [ -n "$faltam" ]; then
  echo "Faltam pacotes do sistema. O comando é:"
  echo "  sudo apt-get install$faltam"
  printf 'Instalar agora? [s/N] '
  read -r sim || sim=
  case $sim in s | S | sim) ;; *) echo "Nada mudou."; exit 0 ;; esac
  sudo apt-get update
  # shellcheck disable=SC2086 # um argumento por pacote
  sudo apt-get install -y $faltam
fi

# Godot 4.8 oficial, só para este usuário. A soma é a publicada pelo projeto Godot.
pasta=${XDG_DATA_HOME:-$HOME/.local/share}/pocket-team-godot
nome=Godot_v4.8-stable_linux.x86_64
soma=3b56f9fe8f0ea24c9af9ed820d6f7897664aef4aa0fba5fa8cfc2ed6022782bba1a7a1ca69b940e680b0e942b3e154c651db1609c9eb9c96f31f2fad8352193b
t=$(mktemp -d)
trap 'rm -rf "${t:?}"' EXIT
case $("$pasta/godot" --version 2>/dev/null || true) in
4.8.stable*) ;;
*)
  echo "Baixando o Godot 4.8..."
  curl -fL --progress-bar -o "$t/godot.zip" "https://github.com/godotengine/godot-builds/releases/download/4.8-stable/$nome.zip"
  echo "$soma  $t/godot.zip" | sha512sum -c --quiet -
  unzip -q "$t/godot.zip" -d "$t/godot"
  mkdir -p "$pasta"
  install -m 755 "$t/godot/$nome" "$pasta/godot"
  ;;
esac

# O programa pronto: o que já estiver aqui (de ./empacotar.sh) ou o publicado no GitHub.
pacote="versoes do Pocket Team/$versao"
if [ ! -f "$pacote/programa.tar.zst" ]; then
  echo "Baixando o Pocket Team $versao..."
  base=https://github.com/Vinicius-RVillela/Pocket-Team/releases/download/v$versao
  curl -fL --progress-bar -o "$t/versao.json" "$base/versao.json"
  # O pacote vai dividido em partes; a soma do versao.json confere o arquivo inteiro.
  i=1
  while curl -fsL -o "$t/parte" "$base/programa.tar.zst.$i"; do
    cat "$t/parte" >>"$t/programa.tar.zst"
    echo "  parte $i"
    i=$((i + 1))
  done
  soma_do_pacote=$(sed -n 's/.*"sha256": *"\([0-9a-f]*\)".*/\1/p' "$t/versao.json")
  echo "$soma_do_pacote  $t/programa.tar.zst" | sha256sum -c --quiet - ||
    { echo "O programa chegou incompleto ou diferente. Tente de novo." >&2; exit 1; }
  mkdir -p "$pacote"
  mv "$t/programa.tar.zst" "$t/versao.json" "$pacote/"
fi
./instalar.sh "$versao"

echo
bwrap --ro-bind / / --unshare-all true 2>/dev/null ||
  echo "Aviso: o isolamento (bubblewrap) não funciona neste sistema. A leitura de arquivos e os testes isolados vão ser recusados."
command -v claude >/dev/null || [ -x "$HOME/.local/bin/claude" ] ||
  echo "Falta o Claude Code, que os agentes usam: veja https://claude.com/claude-code e depois conecte a sua conta."
echo "Abra pelo menu (Pocket Team)."
