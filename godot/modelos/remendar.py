"""Refaz só os bonecos (cabeça, rosto, cabelos, roupas de base, braços, pernas, mãos e tênis) dentro de ../arte/pecas.bin, sem precisar dos
pacotes. Usa o próprio código de pecas.py. Rodar: blender -b --factory-startup -P remendar.py"""
import json
import os
import struct

AQUI = os.path.dirname(os.path.abspath(__file__))
QUERO = [*[f"roupa_{i}" for i in range(6)], *[f"cabelo_{i}{s}" for i in range(6) for s in ("", "_baixo")], "braco_longo", "braco_curto", "perna", "cabeca", "sobrancelhas", "olhos", "olhos_fechados", "olhos_felizes", "boca", "boca_aberta", "mao_e", "mao_d", "pe"]
fonte = open(f"{AQUI}/pecas.py", encoding="utf-8").read()


def trecho(de, ate):
    a = fonte.index(de)
    return fonte[a:fonte.index(ate, a)]


marca = "# ---------------------------------------------------------------- "
exporta = trecho(marca + "exporta", "saida, blend =").replace(
    "bv = {k: arvore(grupos[k], d) for k, d in juntos.items()}", "bv = {k: arvore(grupos[k], d) for k, d in juntos.items() if k in grupos}")
codigo = fonte[:fonte.index(marca + "armário")] + exporta
exec(compile(codigo + """
FEITAS[:] = [o for o in FEITAS if o.name.split(".")[0].split("|")[0] in QUERO]
exportar(f"{AQUI}/_novas.bin")
""", "pecas.py", "exec"))


def abrir(caminho):
    d = open(caminho, "rb").read()
    n = struct.unpack_from("<I", d)[0]
    p, r = 4 + n, {}
    for nome, nv, ni in json.loads(d[4:4 + n]):
        t = nv * 36 + ni * 4
        r[nome] = (nv, ni, d[p:p + t])
        p += t
    return r


arte = f"{AQUI}/../arte/pecas.bin"
tudo = abrir(arte)
tudo.update(abrir(f"{AQUI}/_novas.bin"))
cab = json.dumps([[n, v[0], v[1]] for n, v in tudo.items()]).encode()
with open(arte, "wb") as f:
    f.write(struct.pack("<I", len(cab)) + cab)
    for v in tudo.values():
        f.write(v[2])
os.remove(f"{AQUI}/_novas.bin")
print("REMENDADO", len(tudo), "pecas")
