#!/bin/bash
# Roda um comando numa caixa separada do computador: sem internet, sem a pasta pessoal, sem o
# Claude nem os dados de verdade. Só enxerga /programa (a pasta dada) e /codigo (este projeto, só leitura).
#   testes/caixa.sh pasta comando...
set -eu
codigo=$(cd "$(dirname "$0")/../.." && pwd)
pasta=$1; shift
f=$HOME/.local/share/flatpak
g=$(readlink -f "$f/app/org.godotengine.Godot/current/active/files" 2>/dev/null || true)
mais=(); [ -z "$g" ] || mais=(--ro-bind "$g" /godot --setenv GODOT /godot/bin/godot-bin)
[ ! -d /dev/dri ] || mais+=(--dev-bind /dev/dri /dev/dri)
exec bwrap --unshare-all --die-with-parent --new-session --clearenv \
  --ro-bind /usr /usr --ro-bind /etc /etc --symlink usr/bin /bin --symlink usr/lib /lib --symlink usr/lib /lib64 --symlink usr/bin /sbin \
  --ro-bind /sys /sys --proc /proc --dev /dev "${mais[@]}" --tmpfs /tmp --tmpfs /home --dir /home/teste --dir /run/teste --chmod 0700 /run/teste \
  --ro-bind "$codigo" /codigo --bind "$pasta" /programa --chdir /programa \
  --setenv HOME /home/teste --setenv PATH /usr/bin --setenv XDG_RUNTIME_DIR /run/teste --setenv LANG C.UTF-8 --setenv LC_ALL C.UTF-8 "$@"
