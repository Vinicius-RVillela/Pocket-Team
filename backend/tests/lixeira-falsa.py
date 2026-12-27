#!/usr/bin/env python3
"""Imita `gio trash`, só para os testes: guarda em xdg/Trash, ao lado deste arquivo.

Recusa qualquer coisa de fora da pasta do teste, para um defeito no programa nunca
alcançar um arquivo de verdade.
"""
import os
import sys
import time
import urllib.parse

aqui = os.path.dirname(os.path.realpath(__file__))
item = sys.argv[2]
if sys.argv[1] != "trash" or os.path.realpath(os.path.dirname(item)).find(aqui) != 0:
    sys.exit("fora da pasta do teste: " + item)
lixo = os.path.join(aqui, "xdg", "Trash")
for p in ("files", "info"):
    os.makedirs(os.path.join(lixo, p), exist_ok=True)
nome = os.path.basename(item)
n = 1
while os.path.lexists(os.path.join(lixo, "files", nome)):
    n += 1
    nome = "%s.%d" % (os.path.basename(item), n)
with open(os.path.join(lixo, "info", nome + ".trashinfo"), "w") as f:
    f.write("[Trash Info]\nPath=%s\nDeletionDate=%s\n" % (
        urllib.parse.quote(item), time.strftime("%Y-%m-%dT%H:%M:%S")))
os.rename(item, os.path.join(lixo, "files", nome))
