#!/bin/bash
# Dentro da caixa: a pessoa atualiza pela janela, a nova abre sozinha e pede o login.
set -u
b=$XDG_RUNTIME_DIR/app; mkdir -p "$b" /programa/fotos
for f in claude avisador gravador whisper; do cp /codigo/backend/tests/$f-falso.sh "$b/$f-falso"; chmod +x "$b/$f-falso"; done
# O login passa pelo terminal de verdade (konsole), com um claude de mentira.
export EQUIPE_CLAUDIO_RUNTIME_DIR=$b EQUIPE_CLAUDIO_DATA_DIR=$b/dados CLAUDE_CONFIG_DIR=$b/claude EQUIPE_CLAUDIO_CLAUDE_BIN=$b/claude-falso
export EQUIPE_CLAUDIO_AVISAR=$b/avisador-falso EQUIPE_CLAUDIO_GRAVADOR=$b/gravador-falso EQUIPE_CLAUDIO_WHISPER=$b/whisper-falso
export EQUIPE_CLAUDIO_SECRET_TOOL=/bin/false EQUIPE_CLAUDIO_ABRIR=/bin/true EQUIPE_CLAUDIO_ACORDADO=/bin/false EQUIPE_CLAUDIO_RELOGIO_MS=200 EQUIPE_CLAUDIO_OPENROUTER_URL=http://127.0.0.1:9
export FOTOS=/programa/fotos EQUIPE_CLAUDIO_LIXEIRA=/bin/false EQUIPE_CLAUDIO_ANTIVIRUS=/bin/false EQUIPE_CLAUDIO_IAS=/bin/false EQUIPE_CLAUDIO_SEM_TUTORIAL=1
cp_logs() { cp "$b"/*.log /programa/fotos/ 2>/dev/null; }; trap cp_logs EXIT
r=0
diz() { if [ "$1" = 0 ]; then echo "  ok      $2"; else echo "  FALHOU  $2"; r=1; fi; }
testes() { cp -r /codigo/godot/testes "$1/godot/"; }
# Só o que este teste usa: os outros falam de telas que a 1.0.1 ainda não tem.
mkdir -p /programa/instalado/1.0.1/godot/testes
cp /codigo/godot/testes/{janela,equipe,dia,versao}.* /programa/instalado/1.0.1/godot/testes/
export EQUIPE_CLAUDIO_SKILLS=$b/skills EQUIPE_CLAUDIO_OBSIDIAN=$b/obsidian EQUIPE_CLAUDIO_ATUALIZACOES=/bin/false
FASE=1 timeout 110 /programa/abrir.sh --audio-driver Dummy --resolution 1360x820 res://testes/versao.tscn >"$b/1.log" 2>&1
grep -E "^  |RESULTADO|SCRIPT ERROR|FALHOU" "$b/1.log"
grep -q "RESULTADO: passou" "$b/1.log" && ! grep -qE "SCRIPT ERROR|FALHOU" "$b/1.log"; diz $? "primeira parte"
for i in $(seq 150); do grep -q '"versao": *"1.6.0"' "$b/conexao.json" 2>/dev/null && break; sleep .1; done
grep -q '"versao": *"1.6.0"' "$b/conexao.json"; diz $? "a versão nova abriu sozinha"
[ "$(pgrep -c equipe-claudiod)" = 1 ]; diz $? "só um motor vivo"
sleep 2
n=$(pgrep -f 'path /programa/instalado/1.6.0/godot'); [ "$(echo "$n" | wc -w)" = 1 ]; diz $? "só a janela nova aberta"
pgrep -f 'path /programa/instalado/1.0.1/godot' >/dev/null && r=1 && echo "  FALHOU  a janela antiga ficou"
kill $n; pkill -TERM equipe-claudiod; sleep 1.5
testes /programa/instalado/1.6.0; rm -rf /programa/instalado/1.6.0/godot/.godot
FASE=2 timeout 80 /programa/abrir.sh --audio-driver Dummy --resolution 1360x820 res://testes/versao.tscn >"$b/2.log" 2>&1
grep -E "^  |RESULTADO|SCRIPT ERROR|FALHOU" "$b/2.log"
grep -q "RESULTADO: passou" "$b/2.log" && ! grep -qE "SCRIPT ERROR|FALHOU" "$b/2.log"; diz $? "segunda parte"
! grep -q LOGOUT "$b/login.log"; diz $? "nunca saiu da conta"
[ $r = 0 ] && echo "TUDO: passou" || { echo "TUDO: FALHOU"; tail -5 "$b/1.log" "$b/2.log"; }
exit $r
