#!/bin/sh
# Prepara tudo para abrir com ./abrir.sh: compila o back-end e deixa o Godot ler o projeto.
set -eu
cd "$(dirname "$0")"
(cd ../backend && cargo build --release --target-dir target/final)
./abrir.sh --headless --import >/dev/null 2>&1
echo "Pronto: $PWD/abrir.sh"
