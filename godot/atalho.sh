#!/bin/sh
# atalho.sh raiz pasta-dos-ícones: o atalho do menu e o ícone, para o usuário atual.
# Meta+Alt+F chama a equipe de qualquer tela; dá para trocar em Configurações do Sistema > Atalhos.
set -eu
m=${XDG_DATA_HOME:-$HOME/.local/share}
for t in 32 48 64 128 256 512; do
  p=$m/icons/hicolor/${t}x$t/apps
  mkdir -p "$p"
  cp "$2/$t.png" "$p/pocket-team.png"
done
mkdir -p "$m/applications"
a=$m/applications/my-equip-ia.desktop
cat >"$a.novo" <<D
[Desktop Entry]
Type=Application
Name=Pocket Team
Comment=Sua equipe de agentes no escritório
Exec="$1/abrir.sh"
Icon=pocket-team
Categories=Development;
Terminal=false
StartupWMClass=Pocket Team
Actions=falar;

[Desktop Action falar]
Name=Falar com a equipe
Exec="$1/abrir.sh" --falar
Icon=pocket-team
X-KDE-Shortcuts=Meta+Alt+F
D
mv "$a.novo" "$a"
rm -f "$m/icons/hicolor/scalable/apps/my-equip-ia.svg"
# O comando `pocket`, o "Mandar para a equipe" do Dolphin e o widget do painel.
aqui=$1/atual/godot
[ -x "$aqui/pocket" ] || exit 0
mkdir -p "$HOME/.local/bin" "$m/kio/servicemenus"
ln -sfn "$aqui/pocket" "$HOME/.local/bin/pocket"
s=$m/kio/servicemenus/pocket-team.desktop
sed "s|@PASTA@|$aqui|" "$aqui/kde/pocket-team.desktop" >"$s"
# O Dolphin só mostra o item se o arquivo puder ser executado.
chmod +x "$s"
if command -v kpackagetool6 >/dev/null; then
  kpackagetool6 -t Plasma/Applet -u "$aqui/kde/widget" >/dev/null 2>&1 ||
    kpackagetool6 -t Plasma/Applet -i "$aqui/kde/widget" >/dev/null 2>&1 || true
fi
