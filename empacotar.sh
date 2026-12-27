#!/bin/sh
# Monta a versão do Cargo.toml e põe nas duas pastas que o programa consulta.
#   ./empacotar.sh              pacotes em "atualizacoes" e "versoes do Pocket Team"
#   ./empacotar.sh --instalar   também deixa esta como a versão que abre
# O que há de novo sai de NOVIDADES.txt, uma linha por item.
set -eu
cd "$(dirname "$(readlink -f "$0")")"
raiz=${RAIZ:-$PWD}
versao=$(sed -n 's/^version = "\(.*\)"/\1/p' backend/Cargo.toml | head -1)
[ -n "${PRONTO:-}" ] || (cd backend && cargo build --release --target-dir target/final)
motor=${PRONTO:-backend/target/final/release/equipe-claudiod}
m=$(mktemp -d)
trap 'rm -rf "${m:?}"' EXIT
mkdir "$m/p"
cp "$motor" "$m/p/equipe-claudiod"
# Modelos do Blender e testes só servem para quem mexe no código.
tar -C . --exclude=godot/.godot --exclude=godot/modelos --exclude=godot/testes --exclude=godot/testar.sh --exclude=godot/montar.sh --exclude=godot/.gitignore -cf - godot | tar -C "$m/p" -xf -
tar -C "$m/p" --zstd --owner=0 --group=0 -cf "$m/programa.tar.zst" equipe-claudiod godot
python3 - "$versao" "$m" <<'P'
import datetime, hashlib, json, sys
v, m = sys.argv[1:]
novas = [l.strip() for l in open("NOVIDADES.txt", encoding="utf-8") if l.strip()]
json.dump({"programa": "Pocket Team", "versao": v, "data": datetime.date.today().strftime("%d/%m/%Y"), "novidades": novas,
           "sha256": hashlib.sha256(open(m + "/programa.tar.zst", "rb").read()).hexdigest()},
          open(m + "/versao.json", "w", encoding="utf-8"), ensure_ascii=False, indent=2)
P
for p in "atualizacoes" "versoes do Pocket Team"; do
  mkdir -p "$raiz/$p/$versao"
  cp "$m/programa.tar.zst" "$m/versao.json" "$raiz/$p/$versao/"
done
if [ "${1:-}" = --instalar ]; then
  d=$raiz/instalado/$versao
  mkdir -p "$raiz/instalado"
  rm -rf "${d:?}"
  mv "$m/p" "$d"
  ln -sfn "instalado/$versao" "$raiz/.atual-novo"
  mv -T "$raiz/.atual-novo" "$raiz/atual"
fi
echo "Versão $versao pronta em $raiz"
