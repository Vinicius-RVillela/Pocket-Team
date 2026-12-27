#!/bin/sh
# Abre o Pocket Team na versão atual.
#   ./abrir.sh            abre
#   ./abrir.sh --voltar   volta à versão de antes da última atualização
set -eu
raiz=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
# Na pasta do código não há versão instalada: vale a do computador.
if [ ! -e "$raiz/atual" ]; then
  for d in "$HOME/Pocket Team" "$HOME/MY-EQUIP-IA"; do
    if [ "$raiz" != "$d" ] && [ -x "$d/abrir.sh" ]; then exec "$d/abrir.sh" "$@"; fi
  done
fi
[ -e "$raiz/atual/godot/abrir.sh" ] || { echo "Nenhuma versão instalada em $raiz/instalado." >&2; exit 1; }

if [ "${1:-}" = --voltar ]; then
  [ -s "$raiz/instalado/voltar" ] || { echo "Não há versão anterior para voltar." >&2; exit 1; }
  versao=$(sed -n 1p "$raiz/instalado/voltar")
  copia=$(sed -n 2p "$raiz/instalado/voltar")
  [ -x "$raiz/instalado/$versao/equipe-claudiod" ] && [ -f "$copia/equipe.db" ] || { echo "A versão $versao ou a cópia dela não está mais aqui." >&2; exit 1; }
  conexao=${EQUIPE_CLAUDIO_RUNTIME_DIR:-${XDG_RUNTIME_DIR:-/nada}/equipe-claudio}/conexao.json
  pid=$(sed -n 's/.*"pid": *\([0-9]*\).*/\1/p' "$conexao" 2>/dev/null || true)
  if [ -n "$pid" ] && [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = equipe-claudiod ]; then
    echo "Feche o programa antes de voltar." >&2; exit 1
  fi
  echo "O programa volta para a versão $versao, com as conversas do dia da atualização."
  echo "O que veio depois fica guardado ao lado, na pasta de dados."
  printf 'Continuar? [s/N] '
  read -r sim || sim=
  case $sim in s | S | sim) ;; *) echo "Nada mudou."; exit 0 ;; esac
  dados=${EQUIPE_CLAUDIO_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/equipe-claudio}
  printf %s "$copia" >"$dados/restaurar"
  ln -sfn "instalado/$versao" "$raiz/.atual-novo"
  mv -T "$raiz/.atual-novo" "$raiz/atual"
  rm -f "$raiz/instalado/voltar"
  echo "Pronto. Abra com ./abrir.sh"
  exit 0
fi

v=$(readlink -f "$raiz/atual")
export EQUIPE_CLAUDIO_RAIZ="$raiz" EQUIPE_CLAUDIO_DAEMON="$v/equipe-claudiod" EQUIPE_CLAUDIO_VERSAO="${v##*/}"
exec "$v/godot/abrir.sh" "$@"
