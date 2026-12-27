#!/bin/sh
# Imita o `notify-send`: anota o aviso, espera o clique (arquivo `clique`) e some com SIGINT, ou se quem o chamou sumir.
cd "$(dirname "$0")" || exit 1
printf '%s|' "$@" >>avisos.log
echo >>avisos.log
trap 'echo "fechado" >>avisos.log; exit 0' INT
case "$*" in *--action=*) n=0; while [ ! -e clique ]; do n=$((n + 1)); [ $n -lt 1200 ] && [ -e "$PWD/avisos.log" ] && kill -0 $PPID 2>/dev/null || exit 0; sleep 0.05; done; a=$(cat clique); rm -f clique; echo "${a:-default}" ;; esac
