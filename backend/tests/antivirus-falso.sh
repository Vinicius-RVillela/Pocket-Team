#!/bin/sh
# Imita o clamscan: acusa quem tem a palavra combinada. Roda preso, como o de verdade.
achou=0
while [ "$1" != "--" ]; do shift; done
shift
for a; do
  if grep -q 'VIRUS-DE-MENTIRA' "$a"; then echo "$a: Teste.Mentira FOUND"; achou=1
  elif grep -q 'TRANCADO' "$a"; then echo "$a: Heuristics.Encrypted.Zip FOUND"; achou=1
  else echo "$a: OK"; fi
done
exit $achou
