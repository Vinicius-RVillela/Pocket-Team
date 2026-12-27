#!/bin/sh
# Testa a janela com o back-end real e um Claude simulado. FOTOS=pasta guarda imagens.
# Sem nome, roda todos os roteiros, um de cada vez: juntos, uma janela tira o foco da outra e cancela cliques.
# Para não usar a tela: dbus-run-session -- testes/virtual.sh ./testar.sh nome
# Com nome (janela, limites, equipe, dia, gestao, reforcos, provas, decisoes, projeto, noite, salas, menu, casa, novas, ideias, memoria, vivas, clima, detetive, varanda, primeira, ias, skills, obra, passagem, atalho, pequena, cafe, tocador, camera, facil, jogos, folga ou filmagem), só aquele.
set -eu
cd "$(dirname "$0")"
if [ $# -eq 0 ]; then
  r=0
  ./testar.sh janela || r=1
  ./testar.sh limites || r=1
  ./testar.sh equipe || r=1
  ./testar.sh dia || r=1
  ./testar.sh gestao || r=1
  ./testar.sh reforcos || r=1
  ./testar.sh provas || r=1
  ./testar.sh decisoes || r=1
  ./testar.sh projeto || r=1
  ./testar.sh noite || r=1
  ./testar.sh salas || r=1
  ./testar.sh menu || r=1
  ./testar.sh casa || r=1
  ./testar.sh novas || r=1
  ./testar.sh ideias || r=1
  ./testar.sh memoria || r=1
  ./testar.sh vivas || r=1
  ./testar.sh clima || r=1
  ./testar.sh detetive || r=1
  ./testar.sh varanda || r=1
  ./testar.sh primeira || r=1
  ./testar.sh ias || r=1
  ./testar.sh skills || r=1
  ./testar.sh obra || r=1
  ./testar.sh passagem || r=1
  ./testar.sh atalho || r=1
  ./testar.sh pequena || r=1
  ./testar.sh cafe || r=1
  ./testar.sh tocador || r=1
  ./testar.sh camera || r=1
  ./testar.sh facil || r=1
  ./testar.sh jogos || r=1
  ./testar.sh folga || r=1
  ./testar.sh filmagem || r=1
  exit $r
fi
b=$(mktemp -d)
# Se o teste falhar no meio, o back-end dele também precisa fechar.
limpar() {
  pid=$(sed -n 's/.*"pid": *\([0-9]*\).*/\1/p' "$b/conexao.json" 2>/dev/null || true)
  if [ -n "$pid" ] && tr '\0' '\n' <"/proc/$pid/environ" 2>/dev/null | grep -qxF "EQUIPE_CLAUDIO_RUNTIME_DIR=$b"; then
    kill "$pid" && sleep 1
  fi
  [ -z "${gratuito:-}" ] || kill "$gratuito" 2>/dev/null || true
  rm -rf "$b"
}
trap limpar EXIT
trap 'exit 1' INT TERM
cp ../backend/tests/claude-falso.sh "$b/claude-falso"
printf '#!/bin/sh\necho "$1" >>"%s/abertos.log"\n' "$b" >"$b/abridor"
for f in avisador gravador whisper ytdlp; do cp "../backend/tests/$f-falso.sh" "$b/$f"; chmod +x "$b/$f"; done
export EQUIPE_CLAUDIO_AVISAR="$b/avisador" EQUIPE_CLAUDIO_GRAVADOR="$b/gravador" EQUIPE_CLAUDIO_WHISPER="$b/whisper" EQUIPE_CLAUDIO_YTDLP="$b/ytdlp"
export EQUIPE_CLAUDIO_RELOGIO_MS=200
# Tomada e trava de suspensão de mentira: o teste não mexe na energia do computador.
mkdir -p "$b/energia/ACAD" "$b/energia/BAT1"
echo Mains >"$b/energia/ACAD/type"; echo 1 >"$b/energia/ACAD/online"; echo Battery >"$b/energia/BAT1/type"
printf '#!/bin/sh\nexec sleep 300\n' >"$b/acordado"
export EQUIPE_CLAUDIO_ENERGIA="$b/energia" EQUIPE_CLAUDIO_ACORDADO="$b/acordado"
chmod +x "$b/claude-falso" "$b/abridor" "$b/acordado"
export EQUIPE_CLAUDIO_ABRIR="$b/abridor" EQUIPE_CLAUDIO_DOCUMENTOS="$b/documentos"
# Skills, Obsidian e atualizações do computador também ficam de fora.
mkdir -p "$b/skills" "$b/obsidian"
printf '#!/bin/sh\nexit 2\n' >"$b/atualizacoes"; chmod +x "$b/atualizacoes"
export EQUIPE_CLAUDIO_SKILLS="$b/skills" EQUIPE_CLAUDIO_OBSIDIAN="$b/obsidian" EQUIPE_CLAUDIO_ATUALIZACOES="$b/atualizacoes"
# Nenhum teste chega à lixeira do sistema nem carrega a lista de vírus de verdade.
cp ../backend/tests/lixeira-falsa.py "$b/lixeira"; cp ../backend/tests/antivirus-falso.sh "$b/antivirus"; chmod +x "$b/lixeira" "$b/antivirus"
export EQUIPE_CLAUDIO_LIXEIRA="$b/lixeira" EQUIPE_CLAUDIO_ANTIVIRUS="$b/antivirus" XDG_DATA_HOME="$b/xdg"
# ChatGPT, Gemini, Grok e Muse: só os programas de mentira desta pasta, que começa vazia, e um terminal de mentira.
mkdir -p "$b/ias"; cp ../backend/tests/ia-falsa.sh "$b/ia-falsa"; chmod +x "$b/ia-falsa"
printf '#!/bin/sh\nexec "$@"\n' >"$b/terminal"; chmod +x "$b/terminal"
export EQUIPE_CLAUDIO_IAS="$b/ias" EQUIPE_CLAUDIO_TERMINAL="$b/terminal"
# O menu de abertura e o tutorial têm roteiro próprio.
case "$1" in varanda|primeira) ;; *) export EQUIPE_CLAUDIO_SEM_TUTORIAL=1 ;; esac
case "$1" in menu|primeira) ;; *) export EQUIPE_CLAUDIO_SEM_MENU=1 ;; esac
export EQUIPE_CLAUDIO_RUNTIME_DIR="$b" EQUIPE_CLAUDIO_DATA_DIR="$b/dados" CLAUDE_CONFIG_DIR="$b/claude"
export EQUIPE_CLAUDIO_CLAUDE_BIN="$b/claude-falso" LIBERA="$b/libera"
# O agente gratuito também é de mentira: nada sai deste computador.
printf '#!/bin/sh\necho sk-or-teste\n' >"$b/segredo"
chmod +x "$b/segredo"
export EQUIPE_CLAUDIO_SECRET_TOOL="$b/segredo"
python3 testes/gratuito.py "$b" &
gratuito=$!
for i in $(seq 50); do [ -s "$b/porta" ] && break; sleep .1; done
echo '{"temperature_2m": 9.4, "weather_code": 63}' >"$b/tempo"
export EQUIPE_CLAUDIO_OPENROUTER_URL="http://127.0.0.1:$(cat "$b/porta")" EQUIPE_CLAUDIO_CLIMA="http://127.0.0.1:$(cat "$b/porta")/"
r=0
{ timeout "${LIMITE:-100}" ./abrir.sh --audio-driver Dummy --resolution 1360x820 "res://testes/$1.tscn" || echo "FALHOU: código $?"; } >"$b/saida.log" 2>&1
# Passou, mas o Godot travou ao se despedir do Wayland e a guarda da janela o encerrou.
if grep -q "^RESULTADO: passou" "$b/saida.log"; then sed -i 's/^FALHOU: código 137$/AVISO: a guarda encerrou a janela presa/' "$b/saida.log"; fi
# Em arquivo, e não num cano: o back-end herda a saída e prenderia o teste se a janela travasse.
cat "$b/saida.log"
# Um erro de script não derruba a janela, mas também reprova.
if grep -qE "^FALHOU: código|SCRIPT ERROR|Lambda capture" "$b/saida.log"; then echo "$1: FALHOU"; r=1; fi
if [ -e "$b/conexao.json" ]; then echo "FALHOU: o back-end continuou aberto"; exit 1; fi
echo "$1: janela e back-end fecharam"
exit $r
