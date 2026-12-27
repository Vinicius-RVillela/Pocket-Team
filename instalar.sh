#!/bin/sh
# Instala neste computador, para o usuário atual e sem sudo, a versão pronta em "versoes do Pocket Team".
#   ./instalar.sh 1.0.1
# O programa fica em ~/Pocket Team (ou DESTINO) e ganha atalho no menu. Os dados não são tocados.
set -eu
cd "$(dirname "$(readlink -f "$0")")"
v=${1:?diga a versão, como 1.0.1}
d=${DESTINO:-$HOME/Pocket Team}
pacote="versoes do Pocket Team/$v"
[ -f "$pacote/programa.tar.zst" ] || { echo "Falta $pacote. Rode ./empacotar.sh" >&2; exit 1; }
for x in "$d" "$HOME/MY-EQUIP-IA"; do
  [ ! -e "$x/atual" ] || { echo "Já está instalado em $x. Atualize pelo próprio programa." >&2; exit 1; }
done
soma=$(sed -n 's/.*"sha256": *"\([0-9a-f]*\)".*/\1/p' "$pacote/versao.json")
echo "$soma  $pacote/programa.tar.zst" | sha256sum -c --quiet -
mkdir -p "$d/instalado/$v"
tar --zstd -xf "$pacote/programa.tar.zst" -C "$d/instalado/$v"
for p in "atualizacoes" "versoes do Pocket Team"; do
  mkdir -p "$d/$p"; cp "$p/LEIA-ME.txt" "$d/$p/"; cp -r "$pacote" "$d/$p/"
done
cp abrir.sh "$d/"
ln -s "instalado/$v" "$d/atual"
"$d/abrir.sh" --headless --import >/dev/null 2>&1 ||
  echo "Aviso: o Godot não preparou o programa agora. Rode \"$d/abrir.sh\" para ver o motivo." >&2
sh godot/atalho.sh "$d" godot/arte/icones
echo "Versão $v instalada em $d"
