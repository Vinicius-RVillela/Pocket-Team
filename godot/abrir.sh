#!/bin/sh
# Abre a janela. Usa o Godot do sistema ou o do Flatpak do usuário, sem a caixa de isolamento
# do Flatpak: dentro dela não dá para falar com o back-end nem abrir o Claude.
set -eu
aqui=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
# ./abrir.sh --falar: chama o programa aberto para a frente, na caixa de falar. Para um atalho do KDE.
if [ "${1:-}" = --falar ]; then
  shift
  p=${EQUIPE_CLAUDIO_RUNTIME_DIR:-${XDG_RUNTIME_DIR:?sem XDG_RUNTIME_DIR}/equipe-claudio}
  mkdir -p -m 700 "$p"
  : >"$p/falar"
  pid=$(cat "$p/janela.pid" 2>/dev/null || true)
  # Janela aberta: ela vê o bilhete sozinha. Senão, segue e abre o programa.
  if [ -n "$pid" ] && tr '\0' '\n' <"/proc/$pid/cmdline" 2>/dev/null | grep -qx -- --path; then
    exit 0
  fi
  rm -f "$p/janela.pid"
fi
# Quem abre daqui, sem mais nada, quer o programa: vale a versão atual instalada.
if [ $# -eq 0 ] && [ -z "${EQUIPE_CLAUDIO_RAIZ:-}${EQUIPE_CLAUDIO_DAEMON:-}" ]; then
  for d in "$HOME/Pocket Team" "$HOME/MY-EQUIP-IA"; do
    [ ! -e "$d/atual/godot/abrir.sh" ] || exec "$d/abrir.sh"
  done
fi
if [ -n "${EQUIPE_CLAUDIO_RAIZ:-}" ] && [ -n "${EQUIPE_CLAUDIO_VERSAO:-}" ]; then
  r=$(sh "$aqui/nome-novo.sh" "$EQUIPE_CLAUDIO_RAIZ") || r=$EQUIPE_CLAUDIO_RAIZ
  if [ "$r" != "$EQUIPE_CLAUDIO_RAIZ" ]; then
    v=$r/instalado/$EQUIPE_CLAUDIO_VERSAO
    export EQUIPE_CLAUDIO_RAIZ="$r" EQUIPE_CLAUDIO_DAEMON="$v/equipe-claudiod"
    aqui=$v/godot
  fi
fi
# Versão nova vinda pela atualização: põe o comando pocket, o menu do Dolphin e o widget, uma vez.
if [ -n "${EQUIPE_CLAUDIO_RAIZ:-}" ] && [ -n "${EQUIPE_CLAUDIO_VERSAO:-}" ] && [ "$aqui" = "$EQUIPE_CLAUDIO_RAIZ/instalado/$EQUIPE_CLAUDIO_VERSAO/godot" ] &&
  [ "$EQUIPE_CLAUDIO_RAIZ" = "$HOME/Pocket Team" ]; then
  marca=${XDG_DATA_HOME:-$HOME/.local/share}/pocket-team-atalhos
  if [ "$(cat "$marca" 2>/dev/null)" != "$EQUIPE_CLAUDIO_VERSAO" ]; then
    sh "$aqui/atalho.sh" "$EQUIPE_CLAUDIO_RAIZ" "$aqui/arte/icones" >/dev/null 2>&1 && echo "$EQUIPE_CLAUDIO_VERSAO" >"$marca" || true
  fi
fi
# O Godot que o instalador do Debian e do Mint baixa vem antes: o do sistema pode ser outra versão.
g=${GODOT:-}
proprio=${XDG_DATA_HOME:-$HOME/.local/share}/pocket-team-godot/godot
[ -n "$g" ] || [ ! -x "$proprio" ] || g=$proprio
[ -n "$g" ] || g=$(command -v godot || true)
for f in "$HOME/.local/share/flatpak" /var/lib/flatpak; do
  [ -n "$g" ] || { b=$f/app/org.godotengine.Godot/current/active/files/bin/godot-bin; [ -x "$b" ] && g=$b; } || true
done
if [ -z "$g" ]; then
  como="sudo pacman -S godot"
  [ ! -e /etc/debian_version ] || como="rode ./instalar-debian.sh"
  echo "Falta o Godot 4.8: $como" >&2
  exit 1
fi
[ -d "$aqui/.godot" ] || "$g" --headless --path "$aqui" --import >/dev/null 2>&1
# "Gráficos Ultra", nas Configurações: Forward+ na NVIDIA, só com o notebook na tomada.
ultra=
if [ -e "${XDG_DATA_HOME:-$HOME/.local/share}/equipe-claudio-janela/ultra" ] && grep -qx 1 /sys/class/power_supply/*/online 2>/dev/null &&
  grep -qx 0x10de /sys/class/drm/card*/device/vendor 2>/dev/null; then
  ultra="--rendering-method forward_plus" PLACA=nvidia
fi
# Com duas placas de vídeo, usa a econômica. Para usar a NVIDIA: PLACA=nvidia ./abrir.sh
marcas=$(cat /sys/class/drm/card*/device/vendor 2>/dev/null || true)
case "${PLACA:-}$marcas" in
  nvidia*) ;;
  *0x1002*0x10de* | *0x10de*0x1002* | *0x8086*0x10de* | *0x10de*0x8086*) export VK_LOADER_DRIVERS_DISABLE='*nvidia*' ;;
esac
# shellcheck disable=SC2086 # vazio não pode virar um argumento
exec "$g" --path "$aqui" $ultra "$@"
