#!/bin/sh
# Imita o `pw-record`: o último argumento é o arquivo, que só fica pronto com SIGINT.
b=$(dirname "$0")
for a; do arq=$a; done
echo "$$ $*" >>"$b/gravador.log"
salvar() {
  # 1 s de som; vazio de volume se existir o arquivo `silencio`.
  n=32000; [ -e "$b/curto" ] && n=3200
  printf 'RIFF\000\000\000\000WAVEdata\000\175\000\000' >"$arq"
  if [ -e "$b/silencio" ]; then head -c $n /dev/zero; else head -c $n /dev/zero | tr '\000' '\020'; fi >>"$arq"
  exit 0
}
trap salvar INT
[ -e "$b/sozinho" ] && salvar
while :; do sleep 0.05; done
