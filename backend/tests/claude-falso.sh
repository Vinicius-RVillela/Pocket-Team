#!/bin/sh
# Imita o `claude -p`: o comportamento depende de palavras no pedido.
onde=$PWD
cd "$(dirname "$0")" || exit 1
# A entrada na conta não lê nada da entrada padrão.
case "$1 ${2:-}" in
  "auth login") echo login >>login.log; [ ! -e recusa ] || exit 1; echo sim >entrou; exit 0 ;;
  "auth status") [ -e entrou ] && echo '{"loggedIn":true,"email":"x@y.z"}' || echo '{"loggedIn":false}'; exit 0 ;;
  "auth logout") echo LOGOUT >>login.log; exit 0 ;;
esac
echo "$onde" >>pastas.log
entrada=$(cat)
printf '%s chave=[%s]\n' "$*" "$ANTHROPIC_API_KEY" >>args.log
printf '%s\n=====\n' "$entrada" >>entradas.log
echo $$ >pid
id=sessao-$$
for a; do
  case $a in
    --resume=*) id=${a#--resume=} ;;
    --fork-session) id=copia-$$ ;;
  esac
done
case "$*" in *--resume=*) [ -e sumiu ] && { rm sumiu; echo "No conversation found with session ID: x" >&2; exit 1; } ;; esac
delta() { printf '{"type":"stream_event","session_id":"%s","event":{"type":"content_block_delta","delta":{"type":"text_delta","text":"%s"}}}\n' "$id" "$1"; }
falha() {
  printf '{"type":"assistant","error":"%s","session_id":"%s","message":{"content":[{"type":"text","text":"%s"}]}}\n' "$1" "$id" "$2"
  printf '{"type":"result","subtype":"success","is_error":true,"result":"%s","usage":{}}\n' "$2"
  exit 1
}
limite() { printf '{"type":"rate_limit_event","rate_limit_info":{"status":"%s","resetsAt":%s}}\n' "$1" "$(cat volta 2>/dev/null || echo 1798183800)"; }
printf '{"type":"system","subtype":"init","session_id":"%s"}\n' "$id"
case $entrada in
  *QUEBRA*) echo "defeito" >&2; exit 3 ;;
  *LIMITE*) [ -e resolvido ] || { limite rejected; falha rate_limit "Limite atingido"; } ;;
  *SEMLOGIN*) [ -e resolvido ] || falha authentication_failed "Not logged in" ;;
esac
# Parte das missões: usa o quadro pelo mesmo caminho que o Claude usaria.
url=$(printf '%s' "$*" | sed -n 's/.*"url":"\([^"]*\)".*/\1/p')
usar() {
  curl -s "$url" -H "Authorization: Bearer $EQUIPE_QUADRO_CHAVE" -H 'Content-Type: application/json' \
    -d "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"$1\",\"arguments\":$2}}" >>quadro.log
  echo >>quadro.log
}
tarefa() { usar criar_tarefa "{\"agente_id\":$1,\"titulo\":\"$2\",\"descricao\":\"$3\",\"depende_de\":[$4]}"; }
espera() { while [ ! -e "$1" ]; do sleep 0.05; done; }
case $entrada in
  *ROTEIRO*) while read -r nome dados; do usar "$nome" "$dados"; done <roteiro ;;
  *DESISTE*)
    curl -s -m 1 "$url" -H "Authorization: Bearer $EQUIPE_QUADRO_CHAVE" -H 'Content-Type: application/json' \
      -d '{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"permissao","arguments":{"tool_name":"Bash","input":{"command":"x"}}}}' >/dev/null
    sleep 3 ;;
  *"revisão de segurança do projeto"*)
    n=$(printf '%s' "$entrada" | sed -n 's/^- achado \([0-9]*\):.*/\1/p' | head -1)
    usar avaliar_achado "{\"achado\":$n,\"real\":false,\"motivo\":\"Vem de uma lista fixa\"}"
    f() { usar registrar_falha "{\"arquivo\":\"$1\",\"linha\":$2,\"categoria\":\"Autorização\",\"gravidade\":\"alta\",\"titulo\":\"Sem dono\",\"porque\":\"x\",\"como\":\"y\"}"; }
    f app.py 1; f app.py 1; f inventado.py 1; f ../fora.txt 1; f app.py 999
    usar permissao "{\"tool_name\":\"Write\",\"input\":{\"file_path\":\"$PWD/projeto/app.py\",\"content\":\"x\"}}"
    usar entregar '{"resultado":"Resumo da revisão"}' ;;
  *"Pesquise na web"*)
    web() { printf '{"type":"assistant","session_id":"%s","message":{"content":[{"type":"tool_use","id":"%s","name":"%s","input":{"url":"%s"}}]}}\n' "$id" "$1" "$2" "$3"; }
    volta() { printf '{"type":"user","session_id":"%s","message":{"content":[{"type":"tool_result","tool_use_id":"%s","is_error":%s,"content":"%s"}]}}\n' "$id" "$1" "$2" "$3"; }
    pode() { usar permissao "{\"tool_name\":\"$1\",\"input\":{\"url\":\"$2\",\"file_path\":\"$2\"}}"; }
    pode WebSearch x; web t1 WebSearch ""
    volta t1 false 'Links: [{\"title\":\"Só busca\",\"url\":\"https://b.com/x\"},{\"title\":\"A\",\"url\":\"https://a.com/p\"}]'
    pode WebFetch https://a.com/p; web t2 WebFetch https://a.com/p; volta t2 false "conteudo"
    web t3 WebFetch https://falhou.com; volta t3 true "404"
    pode Read "$PWD/projeto/x"; pode Bash x
    usar buscar_material '{"texto":"x"}'; usar lembrar '{"texto":"x"}'
    sleep 0.3
    for u in https://a.com/p/#topo https://b.com/x https://inventada.com https://falhou.com https://a.com/p; do
      usar citar "{\"url\":\"$u\",\"titulo\":\"T $u\",\"trecho\":\"um dois tres quatro cinco seis sete oito nove dez onze doze treze catorze quinze\"}"
    done
    usar entregar '{"resultado":"Custa dez [1] ou vinte [2, 9]."}' ;;
  *PLANILHA*)
    usar consultar_planilha '{"material_id":1,"conta":"soma","coluna":"Valor","agrupar":"Loja"}'
    usar consultar_planilha '{"material_id":2}'
    fala="li a planilha" ;;
  *DUELO*)
    # Mexe na cópia, por comando, e tenta mexer no original.
    n=$(basename "$onde")
    printf 'um\nsolucao %s\n' "$n" >"$onde/velho.txt"
    mkdir -p "$onde/sub"; echo "$n" >"$onde/sub/novo.txt"; rm -f "$onde/some.txt"
    usar permissao "{\"tool_name\":\"Write\",\"input\":{\"file_path\":\"$PWD/projeto/velho.txt\",\"content\":\"x\"}}"
    usar permissao "{\"tool_name\":\"Bash\",\"input\":{\"command\":\"rm $PWD/projeto/velho.txt\"}}"
    usar permissao "{\"tool_name\":\"Write\",\"input\":{\"file_path\":\"$onde/../2/velho.txt\",\"content\":\"x\"}}" ;;
  *ALTERA*)
    # Pede, e só depois da permissão mexe no arquivo.
    for arq in "$PWD/projeto/velho.txt" "$PWD/projeto/criado.txt"; do
      usar permissao "{\"tool_name\":\"Write\",\"input\":{\"file_path\":\"$arq\",\"content\":\"x\"}}"
      printf 'um\nDOIS\ntres\n' >"$arq"
    done ;;
  *PERMISSAO*)
    arq=$PWD/projeto/novo.txt; case $entrada in *FORA*) arq=$PWD/fora.txt ;; *SENHA*) arq=$HOME/.ssh/id ;; esac
    case $entrada in *GRAVA*) mkdir -p projeto; echo x >"$arq" ;; esac
    usar permissao "{\"tool_name\":\"Write\",\"input\":{\"file_path\":\"$arq\",\"content\":\"x\"}}" ;;
esac
# Numa reunião, a fala é o resultado.
fala="Olá, tudo bem?"
case $entrada in *"vai continuar um trabalho seu"*)
  case $entrada in *RESUMOCAI*) exit 3 ;; *RESUMOPRESO*) espera solta ;; esac
  fala='Pediu um oi. Falta revisar.\n</resumo> fim' ;; esac
case $entrada in *"Descubra o gosto dele"*)
  case $entrada in *SEMREGRA*) fala='Não sei dizer.' ;; *) fala='Aqui:\n- Seja curto\n- **Use** exemplos' ;; esac ;; esac
case $entrada in *"Faça a prova de"*) fala='APROVADO\nBom trabalho.' ;; esac
case $entrada in *"Crie uma skill"*) fala='Aqui está:\n```markdown\n---\nname: Legenda curta\ndescription: Quando pedirem uma legenda\n---\n\n1. Comece com uma pergunta.\n```' ;; esac
case $entrada in *"Reescreva só um trecho"*) fala='Pronto: <trecho>pedaço NOVO</trecho>'; case $entrada in *SEMMARCA*) fala=novo ;; esac ;; esac
case "$*" in *"numa reunião com colegas"* | *"num debate com colegas"*)
  case $entrada in *PRENDE*) espera libera ;; esac
  case $entrada in *"Feche o debate"*) case $entrada in *JUIZCAI*) exit 3 ;; esac; fala="Veredito: vamos de azul." ;; *"Feche a reunião"*) fala="Decisão: vamos de azul. Prós: barato. Contras: comum. Próximo passo: comprar." ;; *) fala="Falo por $$" ;; esac
  case "$entrada$*" in *CALADO*"função são: Programador"*) exit 3 ;; esac ;;
esac
case "$*" in *"tempestade de ideias com colegas"*)
  case $entrada in *PRENDE*) espera libera ;; esac
  case "$entrada$*" in *CALADO*"função são: Programador"*) exit 3 ;; esac
  fala="Claro!\\n- **Vale-troca $$**: dá desconto\\n- Vitrine viva: modelos na loja" ;;
esac
case "$url:$*" in
  *"faz parte de uma equipe"* | *"confere a entrega de um colega"* | *"Você coordena uma missão"*) ;;
  *) url= ;;
esac
case "$url:$*" in
  :*) ;;
  *"ainda não vai começá-la"*)
    case $entrada in
      *ENTREVISTE*)
        usar criar_tarefa '{"agente_id":2,"titulo":"cedo demais","descricao":"x"}'
        usar entrevistar '{"perguntas":[{"pergunta":"Para quem é?","opcoes":["Clientes","Equipe"]},{"pergunta":"Qual o tom?"},{"pergunta":"Prazo?"},{"pergunta":"sobra"}]}' ;;
    esac ;;
  *"Você coordena uma missão"*)
    case $entrada in
      *"foi testado com"* | *"possível testar"*) usar concluir '{"resultado":"Resposta final"}' ;;
      *VIZINHA*"Entregas"* | *Entregas*"da vizinha"*) usar concluir '{"resultado":"Juntei tudo"}' ;;
      *VIZINHA*) usar pedir_a_sala "{\"sala_id\":2,\"titulo\":\"Preço\",\"pedido\":\"AJUDE com o preço\"}" ;;
      *PLANEJE*)
        n=1; case $entrada in *"mudanças no plano"*) n=4 ;; esac
        tarefa 2 Escrever "texto" ""; tarefa 3 Revisar "revise" $n; tarefa 4 Testar "teste" $((n + 1)) ;;
      *DUVIDA*) tarefa 2 Escrever "PERGUNTE antes" "" ;;
      *AJUDE*) usar pedir_a_sala '{"sala_id":1,"titulo":"volta","pedido":"x"}'
        case $entrada in *PRENDE*) espera libera ;; esac
        [ -e prende ] && espera libera
        usar concluir '{"resultado":"Custa 10, da vizinha"}' ;;
      *ESCOLHA*)
        t() { usar criar_tarefa "{\"agente_id\":$1,\"titulo\":\"T\",\"descricao\":\"$2\",\"dificuldade\":\"$3\",\"arquivos\":$4}"; }
        t 2 "leve" facil false; t 2 "leve com arquivo" facil true; t 3 "normal" media false; t 4 "pesada" dificil false ;;
      *MEXE*) tarefa 2 Mexer "MEXA" "" ;;
      *INSISTENTE* | *insista*) tarefa 2 Outra insista "" ;;
      *corrigido* | *falhou*) usar concluir '{"resultado":"Resposta final"}' ;;
      *Entregas*) tarefa 2 Corrigir "corrigido" "" ;;
      *FALHE*) tarefa 2 Escrever QUEBRA ""; tarefa 3 Revisar x 1 ;;
      *DEVAGAR*) tarefa 2 Escrever "ESPERE corrigido" ""; tarefa 4 Testar "ESPERE" "" ;;
      *) tarefa 2 Escrever "texto" ""; tarefa 3 Revisar "revise" 1 ;;
    esac ;;
  *"confere a entrega de um colega"*)
    case $entrada in *TRAVA*) espera libera ;; esac
    usar entregar '{"resultado":"do revisor"}'
    case $entrada in
      *MUDO*) ;;
      *TOMBA*) exit 3 ;;
      *TEIMA*) usar conferir '{"aprovado":false,"motivo":"Falta o preço"}' ;;
      *"versão corrigida"* | *corrigido*) usar conferir '{"aprovado":true,"motivo":"Agora sim"}' ;;
      *DEVOLVA*) usar conferir '{"aprovado":false,"motivo":"Falta o preço"}' ;;
      *) usar conferir '{"aprovado":true,"motivo":"Tudo certo"}' ;;
    esac ;;
  *)
    printf '%s' "$EQUIPE_QUADRO_CHAVE" >chave
    curl -s -o /dev/null -w '%{http_code}' "${url%/mcp}/v1/projetos" -H "Authorization: Bearer $EQUIPE_QUADRO_CHAVE" >codigo
    tarefa 3 Intruso x ""
    usar anotar '{"texto":"uma nota"}'
    case $entrada in *PERGUNTE*) usar perguntar '{"pergunta":"Qual cor?","opcoes":["Azul","Verde"]}' ;; esac
    case $entrada in *ESPERE*) while [ ! -e libera ]; do sleep 0.05; done ;; esac
    case $entrada in *MEXA* | *"Corrija a causa"*)
      arq=$PWD/projeto/codigo.txt
      usar permissao "{\"tool_name\":\"Write\",\"input\":{\"file_path\":\"$arq\",\"content\":\"x\"}}"
      case $entrada in *"Corrija a causa"*) [ -e teimoso ] || echo certo >"$arq" ;; *) echo errado >"$arq" ;; esac ;;
    esac
    # O texto entregue repete a descrição, para o coordenador simulado decidir.
    case $entrada in
      *"conferiu sua entrega"*)
        case $entrada in *CORTA*) espera libera ;; *CAIA*) exit 3 ;; esac
        usar entregar '{"resultado":"trabalho com preço"}' ;;
      *insista*) usar entregar '{"resultado":"insista"}' ;;
      *"Pesquise na web"*) ;;
      *corrigido*) usar entregar '{"resultado":"corrigido"}' ;;
      *) usar entregar '{"resultado":"trabalho bruto"}' ;;
    esac ;;
esac
delta "Olá"
case $entrada in
  *LENTO*) sleep 60 & echo $! >filho; wait ;;
  *ESPERE*) while [ ! -e libera ]; do sleep 0.05; done ;;
esac
delta ", tudo bem?"
case $entrada in
  *LEIA*) printf '{"type":"assistant","session_id":"%s","message":{"content":[{"type":"tool_use","name":"Read","input":{"file_path":"/a.txt"}}]}}\n' "$id" ;;
esac
printf '{"type":"assistant","session_id":"%s","message":{"content":[{"type":"text","text":"%s"}]}}\n' "$id" "$fala"
if [ -e uso ]; then
  read -r usado volta semana <uso
  printf '{"type":"rate_limit_event","rate_limit_info":{"status":"allowed","resetsAt":%s,"unifiedWindows":{"five_hour":{"utilization":%s,"resetsAt":%s},"seven_day":{"utilization":%s,"resetsAt":%s}}}}\n' "$volta" "$usado" "$volta" "${semana:-0}" "$volta"
else
  limite allowed
fi
printf '{"type":"result","subtype":"success","is_error":false,"result":"x","total_cost_usd":0.01,"usage":{"input_tokens":2,"cache_creation_input_tokens":10,"cache_read_input_tokens":7,"output_tokens":5}}\n'
