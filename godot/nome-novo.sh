#!/bin/sh
# O programa se chamava MY EQUIP IA. Na primeira vez que esta versão abre instalada, a pasta, o
# atalho do menu e o ícone passam para Pocket Team. O caminho antigo continua valendo.
#   nome-novo.sh raiz     escreve onde a pasta ficou
# Nada aqui impede o programa de abrir: se um passo não der, fica como estava.
raiz=$1
antiga=$HOME/MY-EQUIP-IA
nova="$HOME/Pocket Team"
if [ "$raiz" = "$antiga" ] && [ ! -L "$antiga" ] && [ ! -e "$nova" ] && [ ! -L "$nova" ]; then
  if mv -T "$antiga" "$nova" 2>/dev/null; then
    ln -s "Pocket Team" "$antiga" 2>/dev/null
    raiz=$nova
  fi
fi
if [ "$raiz" = "$antiga" ] || [ "$raiz" = "$nova" ]; then
  [ ! -d "$raiz/versoes do MY EQUIP IA" ] || [ -e "$raiz/versoes do Pocket Team" ] ||
    mv -T "$raiz/versoes do MY EQUIP IA" "$raiz/versoes do Pocket Team" 2>/dev/null
  m=${XDG_DATA_HOME:-$HOME/.local/share}
  # O arquivo do atalho guarda o nome antigo, para quem o fixou na barra não o perder.
  a=$m/applications/my-equip-ia.desktop
  if [ -f "$a" ] && ! grep -qxF "Icon=pocket-team" "$a"; then
    aqui=$(cd "$(dirname "$(readlink -f "$0")")" && pwd)
    sh "$aqui/atalho.sh" "$raiz" "$raiz/atual/godot/arte/icones" 2>/dev/null
  fi
fi
printf %s "$raiz"
