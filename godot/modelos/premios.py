"""Acrescenta a ../arte/pecas.bin os prêmios dos jogos: quatro chapéus, um par de óculos e cinco móveis, todos CC0.
Usa o código de pecas.py. Rodar: blender -b --factory-startup -Y -P premios.py -- <pasta com os pacotes extraídos>"""
import json
import os
import struct
import sys

AQUI = os.path.dirname(os.path.abspath(__file__))
PASTA = sys.argv[sys.argv.index("--") + 1]
fonte = open(f"{AQUI}/pecas.py", encoding="utf-8").read()


def trecho(de, ate):
    a = fonte.index(de)
    return fonte[a:fonte.index(ate, a)]


marca = "# ---------------------------------------------------------------- "
exporta = trecho(marca + "exporta", "saida, blend =").replace(
    "bv = {k: arvore(grupos[k], d) for k, d in juntos.items()}", "bv = {k: arvore(grupos[k], d) for k, d in juntos.items() if k in grupos}")
ajuda = trecho("def pixels(img):", "def pintar(o):") + trecho("def filtrar(o, quero):", "def mudar(o, f):") + trecho("MADEIRA = {", 'decorar("m_')
extra = '''
IMAGENS = {}
KENNEY = f"{PASTA}/kenney_furniture-kit/Models/GLTF format"


def vestir(destino, arquivo, largura, baixo, cores, z=-0.03, quais=None, frente=None, liso=True):
    """Um modelo baixado, na medida da cabeça: `largura` de ponta a ponta, apoiado em `baixo` (ou com a frente em `frente`)."""
    antes = set(bpy.data.objects)
    if arquivo.endswith(".blend"):
        with bpy.data.libraries.load(arquivo, link=False) as (de, para):
            para.objects = [n for n in de.objects if quais is None or n == quais]
        for o in para.objects:
            COL.objects.link(o)
    else:
        bpy.ops.import_scene.fbx(filepath=arquivo)
    bpy.context.view_layer.update()
    novos = [o for o in bpy.data.objects if o not in antes]
    vira = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))
    malhas = []
    for o in novos:
        if o.type == "MESH":
            me = o.data.copy()
            me.transform(vira @ o.matrix_world)
            malhas.append((me, [m.name if m else "" for m in o.data.materials]))
    co = [v.co for me, _ in malhas for v in me.vertices]
    lo = [min(v[e] for v in co) for e in range(3)]
    hi = [max(v[e] for v in co) for e in range(3)]
    k = largura / (hi[0] - lo[0])
    dz = frente - hi[2] * k if frente is not None else z - (lo[2] + hi[2]) / 2 * k
    for me, nomes in malhas:
        me.transform(Matrix.Translation((-(lo[0] + hi[0]) / 2 * k, baixo - lo[1] * k, dz)) @ Matrix.Scale(k, 4))
        # Lente opaca taparia os olhos: fica só a armação.
        if "Glass" in nomes:
            bm = bmesh.new()
            bm.from_mesh(me)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if nomes[f.material_index] == "Glass"], context="FACES")
            bm.to_mesh(me)
            bm.free()
        for p in me.polygons:
            p.use_smooth = liso
        at = me.color_attributes.new("Cor", "FLOAT_COLOR", "CORNER")
        cor = []
        for p in me.polygons:
            nome = nomes[p.material_index] if p.material_index < len(nomes) else ""
            h = cores.get(nome, cores[""])
            cor += [(h >> 16) / 255, (h >> 8 & 255) / 255, (h & 255) / 255, 1.0] * p.loop_total
        at.data.foreach_set("color", cor)
        n = bpy.data.objects.new("v", me)
        COL.objects.link(n)
        peca(destino, "#", n)
    for o in novos:
        bpy.data.objects.remove(o)


vestir("chapeu_11", f"{PASTA}/straw_hat/straw hat.fbx", 1.3, 0.24, {"": 0xE3BD6A, "cloth": 0xC0392B})
vestir("chapeu_12", f"{PASTA}/top_hat/top hat.fbx", 0.92, 0.3, {"": 0x2B2340}, liso=False)
vestir("chapeu_13", f"{PASTA}/graduation_hat/graduation hat.fbx", 1.02, 0.24, {"": 0x2B2340, "cloth": 0xFFC233})
vestir("chapeu_14", f"{PASTA}/elf_hat/elf hat.fbx", 1.0, 0.2, {"": 0x2FA36B, "hat bell": 0xFFC233})
vestir("rosto_4", f"{PASTA}/lowpoly_glasses/LowPoly Glasses Pack.blend", 0.68, -0.09, {"": 0xD9A520, "black": 0x2B2340}, quais="glasses3.001", frente=0.47)

decorar("m_beliche", "bedBunk", 2.0)
decorar("m_banco", "benchCushion", 2.3)
decorar("m_banqueta", "stoolBar", 2.0)
decorar("m_frigobar", "kitchenFridgeSmall", 2.0)
decorar("m_mesa_redonda", "tableRound", 1.6)
decorar("m_escada", "stairs", 1.5)
exportar(f"{AQUI}/_novas.bin")
'''
codigo = fonte[:fonte.index(marca + "armário")] + exporta + ajuda + extra
exec(compile(codigo, "pecas.py", "exec"))


def abrir(caminho):
    d = open(caminho, "rb").read()
    n = struct.unpack_from("<I", d)[0]
    p, r = 4 + n, {}
    for nome, nv, ni in json.loads(d[4:4 + n]):
        t = nv * 36 + ni * 4
        r[nome] = (nv, ni, d[p:p + t])
        p += t
    return r


NOVAS = ["chapeu_11", "chapeu_12", "chapeu_13", "chapeu_14", "rosto_4", "m_beliche", "m_banco", "m_banqueta", "m_frigobar", "m_mesa_redonda", "m_escada"]
arte = f"{AQUI}/../arte/pecas.bin"
tudo = abrir(arte)
novas = abrir(f"{AQUI}/_novas.bin")
tudo.update({n: novas[n] for n in NOVAS})
cab = json.dumps([[n, v[0], v[1]] for n, v in tudo.items()]).encode()
with open(arte, "wb") as f:
    f.write(struct.pack("<I", len(cab)) + cab)
    for v in tudo.values():
        f.write(v[2])
os.remove(f"{AQUI}/_novas.bin")
print("PREMIOS", {n: tudo[n][1] // 3 for n in NOVAS})
