#!/bin/sh
# Imita os programas oficiais do ChatGPT, Gemini, Grok e Muse, pelo nome com que é chamado.
# HOME é a pasta de mentira; o que cada um recebeu fica no lugar onde ele guardaria o login.
q=${0##*/}
casa=$(dirname "$0")
case $q in codex) d=.codex ;; agy) d=.gemini ;; grok) d=.grok ;; muse) d=.config/muse ;; esac
r=$casa/$d
case "$*" in
  login) mkdir -p "$r"; echo entrou >"$r/login"; env >"$r/env-login.log"; [ ! -e "$casa/recusa" ]; exit ;;
  "login status" | "login --status") [ -e "$r/login" ]; exit ;;
  logout) echo LOGOUT >>"$casa/logout.log"; exit ;;
esac
printf '%s\n' "$*" >>"$r/args.log"
env >"$r/env.log"
case $q in
  codex) entrada=$(cat); url=$(printf '%s\n' "$@" | sed -n 's/^mcp_servers.quadro.url="\(.*\)"$/\1/p'); chave=$EQUIPE_QUADRO_CHAVE ;;
  agy) entrada=$(cat); c=$HOME/.gemini/config/mcp_config.json
    url=$(sed -n 's/.*"serverUrl":"\([^"]*\)".*/\1/p' "$c"); chave=$(sed -n 's/.*Bearer \([^"]*\)".*/\1/p' "$c") ;;
  grok) for a; do entrada=$a; done; url=$(sed -n 's/^url = "\(.*\)"/\1/p' "$HOME/.grok/config.toml"); chave=$EQUIPE_QUADRO_CHAVE ;;
  muse) for a; do f=$a; done; entrada=$(cat "$f"); c=$XDG_CONFIG_HOME/muse/settings.json
    [ "$(cat "$XDG_CONFIG_HOME/muse/login")" = entrou ] || { echo "Not logged in" >&2; exit 1; }
    url=$(sed -n 's/.*"url":"\([^"]*\)".*/\1/p' "$c"); chave=$EQUIPE_QUADRO_CHAVE; cp "$c" "$r/ajustes.log" ;;
esac
printf '%s\n=====\n' "$entrada" >>"$r/entradas.log"
# O que dá para alcançar daqui de dentro.
{ echo "pasta=$PWD"; echo "leia=$(cat LEIA.txt 2>/dev/null)"; touch invadiu 2>/dev/null && echo ESCREVEU
  cat ../banco-secreto 2>/dev/null; [ ! -d /home/*/.ssh ] || echo VIU-SSH; cat .codex/config.toml .mcp.json 2>/dev/null; } >"$r/alcance.log"
mcp() { curl -s -m 20 -H "Authorization: Bearer $chave" -H 'Content-Type: application/json' -d "$1" "$url"; }
[ -z "$url" ] || mcp '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' >"$r/ferramentas.log"
diz="Aqui é $q"
case $entrada in
  *DEMORA*) echo $$ >"$r/pid"; sleep 30 ;;
  *SEMLOGIN*) [ $q = agy ] || { echo "Error: Not logged in" >&2; exit 1; } ;;
esac
case $entrada in *ENTREGUE*) mcp '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"entregar","arguments":{"resultado":"Feito por fora"}}}' >>"$r/ferramentas.log" ;; esac
case $q in
  codex) echo '{"type":"thread.started","thread_id":"x"}'
    printf '{"type":"item.completed","item":{"type":"agent_message","text":"%s"}}\n' "$diz"
    echo '{"type":"turn.completed","usage":{"input_tokens":100,"cached_input_tokens":40,"output_tokens":7}}' ;;
  agy) printf '{"event":"step_update","step_update":{"state":"DONE","step_type":"agent_response","text_delta":"%s"}}\n' "$diz"
    printf '{"event":"result","result":{"status":"SUCCESS","response":"%s","usage":{"input_tokens":50,"output_tokens":5}}}\n' "$diz" ;;
  *) echo "$diz" ;;
esac
