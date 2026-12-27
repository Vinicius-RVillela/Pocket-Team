#!/bin/sh
b=$(dirname "$0")
echo "$$ $*" >>"$b/whisper.log"
[ -e "$b/demora" ] && sleep 30
# Com arquivo de saída é legenda; sem ele, é voz.
saida=
for a; do [ "$antes" = --output-file ] && saida=$a; antes=$a; done
if [ -n "$saida" ]; then
  echo "whisper_print_progress_callback: progress =  50%" >&2
  [ -e "$b/mudo" ] && { : >"$saida.srt"; exit 0; }
  printf '1\n00:00:00,000 --> 00:00:00,900\nBom dia\n\n' >"$saida.srt"
  exit 0
fi
printf '\n [Música]\n Bom dia,\n equipe.\n'
