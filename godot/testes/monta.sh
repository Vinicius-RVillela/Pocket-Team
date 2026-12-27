#!/bin/bash
# monta.sh pasta pacote-instalado pacote-novo: uma instalação de teste com o novo ainda guardado.
# Os pacotes são pastas com programa.tar.zst e versao.json, e o nome delas é a versão.
set -eu
d=$1; a=$(basename "$2"); n=$(basename "$3")
[ ! -e "$d" ] || { echo "$d já existe" >&2; exit 1; }
mkdir -p "$d/instalado/$a" "$d/atualizacoes" "$d/versoes do MY EQUIP IA" "$d/guardadas"
tar --zstd -xf "$2/programa.tar.zst" -C "$d/instalado/$a"
cp -r "$2" "$d/atualizacoes/"; cp -r "$2" "$d/versoes do MY EQUIP IA/"
cp -r "$3" "$d/guardadas/$n"
cp "$(dirname "$0")/../../abrir.sh" "$d/"
ln -s "instalado/$a" "$d/atual"
