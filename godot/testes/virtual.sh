#!/bin/sh
# Roda um comando numa tela virtual do KWin, sem ocupar a do usuário nem depender dela:
#   dbus-run-session -- testes/virtual.sh ./testar.sh dia
s=wl-teste-$$
kwin_wayland --virtual --width 1920 --height 1080 --no-lockscreen --no-global-shortcuts --socket "$s" >/dev/null 2>&1 &
k=$!
# O KDE abre serviços nesta sessão de mentira, e eles não saem sozinhos.
limpar() {
  kill $k 2>/dev/null
  case "${DBUS_SESSION_BUS_ADDRESS:-}" in unix:path=/tmp/dbus-*) ;; *) return ;; esac
  for q in $(pgrep -u "$(id -u)"); do
    [ "$q" != $$ ] && [ "$q" != "$PPID" ] && tr '\0' '\n' <"/proc/$q/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$q" 2>/dev/null
  done
}
trap limpar EXIT
for i in $(seq 50); do [ -S "$XDG_RUNTIME_DIR/$s" ] && break; sleep .1; done
WAYLAND_DISPLAY=$s DISPLAY= "$@"
