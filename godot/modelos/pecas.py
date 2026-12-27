"""Modela tudo o que aparece em 3D. Rodar com ./gerar.sh (precisa das pastas dos pacotes).

Tudo já nasce nas medidas da janela: x para a direita, y para cima, z para a
frente. Cada objeto se chama "peça|tinta". Tinta que muda (pele, roupa, parede)
vira um número que o Godot troca por cor; as outras já vão pintadas no modelo.
"""
import glob
import json
import math
import os
import struct
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector
from mathutils.bvhtree import BVHTree

bpy.ops.wm.read_factory_settings(use_empty=True)
COL = bpy.context.scene.collection
FEITAS = []


def objeto(bm, nome="t"):
    me = bpy.data.meshes.new(nome)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    o = bpy.data.objects.new(nome, me)
    COL.objects.link(o)
    return o


def modificar(o, *mods):
    for tipo, props in mods:
        m = o.modifiers.new(tipo, tipo)
        for k, v in props.items():
            setattr(m, k, v)
    bpy.context.view_layer.update()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    o.modifiers.clear()
    o.data = me
    return o


def lugar(c, s=(1, 1, 1), giro=(0, 0, 0)):
    return Matrix.LocRotScale(Vector(c), Euler(giro), Vector(s))


def bola(c, s, giro=(0, 0, 0), sub=4):
    bm = bmesh.new()
    s = s if isinstance(s, tuple) else (s, s, s)
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1, matrix=lugar(c, s, giro))
    return objeto(bm)


def caixa(c, s, raio=0.03, giro=(0, 0, 0), seg=3):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Diagonal((*s, 1)))
    o = objeto(bm)
    modificar(o, ("BEVEL", dict(width=min(raio, min(s) * 0.49), segments=seg, harden_normals=True,
                                limit_method="NONE")))
    o.data.transform(lugar(c, giro=giro))
    return o


def suave(pontos, passos):
    """Curva que passa por todos os pontos (de qualquer tamanho)."""
    p = [Vector(x) for x in pontos]
    em = lambda i: p[max(0, min(len(p) - 1, i))]
    r = []
    for i in range(len(p) - 1):
        for k in range(passos):
            t = k / passos
            r.append(0.5 * (2 * em(i) + (em(i + 1) - em(i - 1)) * t
                            + (2 * em(i - 1) - 5 * em(i) + 4 * em(i + 1) - em(i + 2)) * t * t
                            + (3 * em(i) - em(i - 1) - 3 * em(i + 1) + em(i + 2)) * t ** 3))
    return r + [p[-1]]


def torno(perfil, c=(0, 0, 0), s=(1, 1, 1), voltas=48, passos=5, giro=(0, 0, 0)):
    """Gira (raio, altura) em volta do eixo vertical, de baixo para cima."""
    pf = suave([(r, y) for r, y in perfil], passos)
    bm = bmesh.new()
    aneis = []
    for q in pf:
        r = max(q[0], 0)
        if r < 1e-4:
            aneis.append([bm.verts.new((0, q[1], 0))])
        else:
            aneis.append([bm.verts.new((r * math.sin(2 * math.pi * i / voltas), q[1],
                                        r * math.cos(2 * math.pi * i / voltas))) for i in range(voltas)])
    for a, b in zip(aneis, aneis[1:]):
        for i in range(voltas):
            j = (i + 1) % voltas
            f = list(dict.fromkeys([a[i % len(a)], a[j % len(a)], b[j % len(b)], b[i % len(b)]]))
            if len(f) > 2:
                bm.faces.new(f)
    for a, volta in ((aneis[0], True), (aneis[-1], False)):
        if len(a) > 1:
            bm.faces.new(a[::-1] if volta else a)
    bm.transform(lugar(c, s, giro))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return objeto(bm)


def mecha(pontos, raios, achata=1.0, passos=5):
    """Fio grosso: bolas em fila, que depois viram uma massa só."""
    q = suave([(*p, r) for p, r in zip(pontos, raios)], passos)
    return juntar([bola(p[:3], (p[3], p[3] * achata, p[3]), sub=2) for p in q])


def tubo(pontos, raio, passos=6, voltas=14):
    q = [Vector(p) for p in suave(pontos, passos)]
    bm = bmesh.new()
    aneis = []
    ref = Vector((0, 0, 1)) if abs((q[-1] - q[0]).normalized().z) < 0.8 else Vector((0, 1, 0))
    n = len(q)
    for i, p in enumerate(q):
        t = (q[min(i + 1, n - 1)] - q[max(i - 1, 0)]).normalized()
        u = ref.cross(t).normalized()
        v = t.cross(u)
        aneis.append([bm.verts.new(p + raio * (u * math.cos(a) + v * math.sin(a)))
                      for a in (2 * math.pi * k / voltas for k in range(voltas))])
    for a, b in zip(aneis, aneis[1:]):
        for i in range(voltas):
            bm.faces.new((a[i], a[(i + 1) % voltas], b[(i + 1) % voltas], b[i]))
    bm.faces.new(aneis[0][::-1])
    bm.faces.new(aneis[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = objeto(bm)
    return juntar([o, bola(q[0], raio * 0.99, sub=2), bola(q[-1], raio * 0.99, sub=2)])


def argola(c, raio, grossura, s=(1, 1, 1), giro=(0, 0, 0), voltas=44, secao=14):
    """Deitada: o furo aponta para cima."""
    bm = bmesh.new()
    vs = [[bm.verts.new(((raio + grossura * math.cos(b)) * math.sin(a), grossura * math.sin(b),
                         (raio + grossura * math.cos(b)) * math.cos(a)))
           for b in (2 * math.pi * j / secao for j in range(secao))]
          for a in (2 * math.pi * i / voltas for i in range(voltas))]
    for i in range(voltas):
        for j in range(secao):
            a, b = vs[i], vs[(i + 1) % voltas]
            bm.faces.new((a[j], b[j], b[(j + 1) % secao], a[(j + 1) % secao]))
    bm.transform(lugar(c, s, giro))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return objeto(bm)


def juntar(objs):
    bm = bmesh.new()
    for o in objs:
        bm.from_mesh(o.data)
        bpy.data.objects.remove(o)
    return objeto(bm)


def copia(o):
    n = bpy.data.objects.new("c", o.data.copy())
    COL.objects.link(n)
    return n


def massa(objs, voxel=0.014, liso=6, faces=1800, tirar=()):
    """Funde tudo numa peça só, como massinha, tira pedaços e alisa."""
    voxel, liso, faces = voxel * 0.82, int(liso * 1.4) + 1, int(faces * 2)
    o = modificar(juntar(objs), ("REMESH", dict(mode="VOXEL", voxel_size=voxel)))
    for t in tirar:
        modificar(o, ("BOOLEAN", dict(operation="DIFFERENCE", solver="EXACT", object=t)))
    if tirar:
        modificar(o, ("REMESH", dict(mode="VOXEL", voxel_size=voxel)))
        for t in tirar:
            bpy.data.objects.remove(t)
    modificar(o, ("SMOOTH", dict(factor=0.5, iterations=liso)))
    n = len(o.data.polygons) * 2
    if n > faces:
        modificar(o, ("DECIMATE", dict(ratio=faces / n)))
    return o


def pedaco(corpo, quero, fora=0.002, grosso=0.02, voxel=0.0065, liso=9, faces=900):
    """Recorte do corpo com espessura: avental, gola e listras seguem a curva dele."""
    bm = bmesh.new()
    bm.from_mesh(corpo.data)
    bm.normal_update()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not quero(*f.calc_center_median())], context="FACES")
    for v in bm.verts:
        v.co += v.normal * fora
    o = modificar(objeto(bm), ("SOLIDIFY", dict(thickness=grosso, offset=1)))
    return massa([o], voxel, liso, faces)


def peca(nome, material, *objs):
    o = objs[0] if len(objs) == 1 else juntar(list(objs))
    o.name = f"{nome}|{material}"
    for p in o.data.polygons:
        p.use_smooth = True
    FEITAS.append(o)
    return o


LADOS = (-1, 1)

# ---------------------------------------------------------------- cabeça

peca("cabeca", "pele", massa([
    bola((0, 0.03, -0.01), (0.43, 0.385, 0.40)),
    bola((0, -0.13, 0.03), (0.395, 0.26, 0.355)),
    bola((0, -0.075, 0.405), (0.058, 0.047, 0.052)),
    *[bola((l * 0.43, -0.04, -0.01), (0.06, 0.092, 0.07)) for l in LADOS],
], 0.011, 8, 6200))
peca("cabeca", "sombra", *[bola((l * 0.474, -0.04, 0.012), (0.022, 0.05, 0.036), (0, l * 0.3, 0), 2) for l in LADOS],
     # A dobra de dentro da orelha.
     *[tubo([(l * 0.468, 0.022, 0.028), (l * 0.483, -0.022, 0.044), (l * 0.482, -0.068, 0.028), (l * 0.466, -0.082, 0.006)], 0.0085, 4, 8) for l in LADOS])
peca("cabeca", "rubor", *[bola((l * 0.262, -0.15, 0.29), (0.066, 0.042, 0.025), (0, l * 0.72, 0), 3) for l in LADOS])
# Numa peça à parte: a janela troca pelas de expressão.
peca("sobrancelhas", "cabelo", *[massa([mecha(
    [(l * 0.075, 0.148, 0.392), (l * 0.15, 0.18, 0.378), (l * 0.225, 0.15, 0.34)],
    [0.018, 0.026, 0.014], 0.9)], 0.007, 4, 260) for l in LADOS])
OLHO, RAIOS = (0.152, 0.0, 0.335), (0.094, 0.122, 0.074)


def no_olho(l, dx, dy, fora=0.0):
    """Ponto na superfície do olho, `dx` e `dy` em radianos a partir da frente."""
    d = Vector((math.sin(dx) * math.cos(dy), math.sin(dy), math.cos(dx) * math.cos(dy)))
    p = Vector([a * (r + fora) for a, r in zip(d, RAIOS)])
    p.rotate(Euler((0, l * 0.28, 0)))
    return p + Vector((l * OLHO[0], OLHO[1], OLHO[2]))


def disco(l, dx, dy, ax, ay, fora):
    """Mancha redonda que segue a curva do olho."""
    bm = bmesh.new()
    aneis = [[bm.verts.new(no_olho(l, dx, dy, fora))]]
    for k in range(1, 6):
        t = k / 5
        # A borda mergulha no olho, para não ficar um degrau.
        f = fora if k < 5 else -0.004
        aneis.append([bm.verts.new(no_olho(l, dx + math.sin(a) * ax * t, dy + math.cos(a) * ay * t, f))
                      for a in (2 * math.pi * i / 32 for i in range(32))])
    for a, b in zip(aneis, aneis[1:]):
        for i in range(32):
            j = (i + 1) % 32
            bm.faces.new(list(dict.fromkeys([a[i % len(a)], b[i], b[j], a[j % len(a)]])))
    for f in bm.faces:
        f.normal_update()
        if f.normal.z < 0:
            f.normal_flip()
    return objeto(bm)


# Os dois olham para a frente: a íris compensa o giro do olho para fora.
peca("olhos", "branco", *[bola((l * OLHO[0], OLHO[1], OLHO[2]), RAIOS, (0, l * 0.28, 0), 4) for l in LADOS])
peca("olhos", "iris", *[disco(l, -l * 0.3, -0.03, 0.62, 0.62, 0.0025) for l in LADOS])
peca("olhos", "escuro", *[disco(l, -l * 0.3, -0.03, 0.42, 0.44, 0.005) for l in LADOS],
     *[tubo([no_olho(l, 1.25 * math.sin(a), 0.98 * math.cos(a), 0.003) for a in (-1.25 + 2.5 * i / 8 for i in range(9))], 0.0115, 3, 8) for l in LADOS],
     # Dois cílios curtos no canto de fora de cada olho.
     *[tubo([no_olho(l, l * 1.25 * math.sin(a), 0.98 * math.cos(a), 0.004), no_olho(l, l * 1.25 * math.sin(a), 0.98 * math.cos(a), 0.004) + Vector((l * dx, dy, 0))], 0.0055, 3, 6)
       for l in LADOS for a, dx, dy in ((0.75, 0.01, 0.016), (1.05, 0.017, 0.01))])
peca("olhos", "sombra", *[tubo([no_olho(l, 1.05 * math.sin(a), 1.3 * math.cos(a), 0.006) for a in (-0.75 + 1.5 * i / 6 for i in range(7))], 0.0055, 3, 6) for l in LADOS])
peca("olhos", "brilho", *[disco(l, -l * 0.3 + 0.2, 0.24, 0.17, 0.17, 0.0085) for l in LADOS],
     *[disco(l, -l * 0.3 - 0.2, -0.26, 0.08, 0.08, 0.0085) for l in LADOS])
# Piscar e rir trocam o olho inteiro, em vez de achatá-lo.
arco = lambda l, h: tubo([(l * 0.152 + 0.082 * x, -0.012 + h * (1 - x * x), 0.386 - 0.02 * abs(x + l * 0.6)) for x in (-1, -0.6, -0.2, 0.2, 0.6, 1)], 0.0145, 4, 10)
peca("olhos_fechados", "escuro", *[arco(l, -0.035) for l in LADOS])
peca("olhos_felizes", "escuro", *[arco(l, 0.062) for l in LADOS])
peca("boca", "boca", tubo([(-0.078, -0.178, 0.366), (-0.04, -0.208, 0.379), (0, -0.217, 0.383),
                           (0.04, -0.208, 0.379), (0.078, -0.178, 0.366)], 0.0125, 4, 8))
peca("boca", "rubor", tubo([(-0.034, -0.233, 0.374), (0, -0.242, 0.378), (0.034, -0.233, 0.374)], 0.008, 4, 6))
corte = caixa((0, -0.075, 0.4), (0.5, 0.2, 0.5), 0.001)
peca("boca_aberta", "boca", massa([bola((0, -0.172, 0.352), (0.105, 0.105, 0.05))], 0.007, 3, 500, [corte]))
peca("boca_aberta", "rubor", bola((0, -0.248, 0.385), (0.055, 0.024, 0.016), sub=2))
peca("boca_aberta", "branco", caixa((0, -0.187, 0.397), (0.14, 0.026, 0.014), 0.006))


# ---------------------------------------------------------------- cabelos

def rosto():
    """O que fica livre de cabelo."""
    return [bola((0, -0.13, 0.42), (0.375, 0.36, 0.44)), caixa((0, -0.62, 0), (2, 0.8, 2), 0.001)]


def touca():
    return bola((0, 0.045, -0.035), (0.462, 0.42, 0.44))


def cabelo(nome, partes, atras=(), faces=5200, voxel=0.011):
    """`partes` são aparadas em volta do rosto; `atras` fica inteiro."""
    todo = massa([touca(), *partes], voxel, 3, 30000, rosto())
    if atras:
        todo = massa([todo, *atras], voxel, 3, 30000)
    # Com chapéu, só aparece o que passa por baixo dele.
    baixo = massa([copia(todo)], voxel, 3, faces // 2, [caixa((0, 0.665, 0), (3, 1, 3), 0.001, (0.12, 0, 0))])
    peca(f"cabelo_{nome}_baixo", "cabelo", baixo)
    peca(f"cabelo_{nome}", "cabelo", massa([todo], voxel, 2, faces))


# Franja jogada de lado, em gomos grossos, e um topete.
FRANJA = lambda: [
    mecha([(-0.16, 0.40, 0.10), (-0.02, 0.41, 0.28), (0.16, 0.33, 0.37), (0.31, 0.19, 0.30)], [0.08, 0.10, 0.085, 0.03]),
    mecha([(-0.18, 0.38, 0.08), (-0.16, 0.37, 0.27), (-0.05, 0.31, 0.385), (0.09, 0.245, 0.40)], [0.08, 0.095, 0.075, 0.025]),
    mecha([(-0.20, 0.36, 0.08), (-0.29, 0.31, 0.21), (-0.31, 0.22, 0.28), (-0.27, 0.13, 0.33)], [0.08, 0.09, 0.07, 0.022]),
]
cabelo("0", [], [*FRANJA(),
    mecha([(-0.12, 0.44, 0.02), (0.05, 0.50, 0.02), (0.20, 0.47, -0.02), (0.30, 0.50, -0.06)], [0.08, 0.095, 0.07, 0.02]),
    mecha([(0.0, 0.42, -0.15), (0.12, 0.45, -0.22), (0.2, 0.42, -0.32)], [0.09, 0.08, 0.02]),
    mecha([(-0.15, 0.42, -0.1), (-0.2, 0.46, -0.2), (-0.17, 0.44, -0.33)], [0.09, 0.075, 0.02]),
    *[mecha([(l * 0.43, 0.08, 0.05), (l * 0.445, -0.03, 0.12), (l * 0.425, -0.13, 0.15)], [0.05, 0.045, 0.015]) for l in LADOS],
])
espetos = []
for i in range(13):
    a = i * 2.4
    h = min(1, 0.2 + 0.8 * i / 12)
    d = Vector((math.sin(a) * math.sqrt(1 - h * h), h, math.cos(a) * math.sqrt(1 - h * h) * 0.9 + 0.12)).normalized()
    b = Vector((0, 0.05, -0.03)) + d * 0.36
    espetos.append(mecha([b, b + d * 0.14, b + d * 0.27 + Vector((0.03, 0.03, 0.02))], [0.13, 0.085, 0.014]))
cabelo("1", [], espetos)
RISCA = lambda: [
    mecha([(0.03, 0.43, 0.10), (0.14, 0.38, 0.28), (0.29, 0.25, 0.30), (0.41, 0.08, 0.17)], [0.07, 0.09, 0.08, 0.035]),
    mecha([(-0.01, 0.43, 0.10), (-0.14, 0.38, 0.28), (-0.29, 0.25, 0.30), (-0.41, 0.08, 0.17)], [0.07, 0.09, 0.08, 0.035]),
]
cabelo("2", [], [*RISCA(), bola((0, 0.55, -0.12), (0.18, 0.165, 0.18)),
    mecha([(-0.12, 0.60, -0.02), (0.05, 0.66, 0.0), (0.14, 0.58, -0.02)], [0.05, 0.06, 0.04])])
peca("cabelo_2", "roupa", argola((0, 0.435, -0.095), 0.115, 0.036, giro=(-0.2, 0, 0)))
cachos = []
for i in range(46):
    a, h = i * 2.399, i / 45
    y = 0.47 - h * 0.72
    r = math.sqrt(max(0, 1 - ((y - 0.03) / 0.47) ** 2)) * 0.44
    x, z = math.sin(a) * r, math.cos(a) * r - 0.04
    if z > 0.1 and y < 0.25 or z > -0.02 and y < -0.05:
        continue
    cachos.append(bola((x, y, z), 0.108 + 0.022 * math.sin(i * 1.7), sub=3))
cabelo("3", [], cachos, 6500, 0.011)
cabelo("4", [], [*RISCA(),
    mecha([(0, 0.2, -0.26), (0, -0.1, -0.32), (0, -0.34, -0.30), (0, -0.52, -0.25)], [0.24, 0.25, 0.22, 0.10]),
    *[mecha([(l * 0.24, 0.1, -0.24), (l * 0.31, -0.15, -0.25), (l * 0.30, -0.36, -0.20), (l * 0.25, -0.52, -0.14)], [0.18, 0.17, 0.14, 0.05]) for l in LADOS],
    *[mecha([(l * 0.42, 0.10, 0.10), (l * 0.445, -0.10, 0.12), (l * 0.42, -0.30, 0.13), (l * 0.36, -0.42, 0.16)], [0.055, 0.065, 0.055, 0.015]) for l in LADOS],
])
cabelo("5", [], [*FRANJA(),
    mecha([(0, 0.24, -0.42), (0.02, 0.27, -0.58), (0.05, 0.10, -0.68), (0.04, -0.12, -0.64), (0.0, -0.27, -0.56)], [0.09, 0.13, 0.15, 0.12, 0.03])])
peca("cabelo_5", "roupa", argola((0, 0.245, -0.475), 0.085, 0.034, giro=(1.35, 0, 0)))

# ---------------------------------------------------------------- chapéus

def metade(o, y, giro=0.0):
    """Só o que está acima de `y`."""
    return massa([o], 0.013, 5, 1500, [caixa((0, y - 1, 0), (3, 2, 3), 0.001, (giro, 0, 0))])


peca("chapeu_1", "roupa", metade(bola((0, 0.13, -0.025), (0.492, 0.395, 0.475)), 0.12, -0.05))
aba = bmesh.new()
bmesh.ops.create_grid(aba, x_segments=24, y_segments=14, size=1)
for v in aba.verts:
    a, t = v.co.x, (v.co.y + 1) / 2
    x = a * 0.36 * (1 - 0.32 * t ** 2.2)
    frente = 0.36 * math.sqrt(max(0, 1 - (a * 0.36 / 0.5) ** 2)) + 0.07
    v.co = (x, 0.165 + 0.015 * t - 0.62 * x * x, frente + t * 0.36 * math.sqrt(max(0, 1 - 0.55 * a * a)))
peca("chapeu_1", "barra", massa([modificar(objeto(aba), ("SOLIDIFY", dict(thickness=0.034, offset=0)))], 0.009, 5, 900))
peca("chapeu_1", "barra", bola((0, 0.525, -0.03), (0.05, 0.028, 0.05), sub=2))
peca("chapeu_1", "branco", bola((0, 0.33, 0.385), (0.10, 0.10, 0.028), (-0.62, 0, 0), 3))
peca("chapeu_2", "branco",
     torno([(0.40, 0.15), (0.445, 0.17), (0.425, 0.33), (0.38, 0.37), (0, 0.37)], (0, 0, -0.03), (1, 1, 0.97), 36),
     massa([bola((0, 0.49, -0.03), (0.36, 0.19, 0.35)), *[bola((math.sin(a) * 0.27, 0.49, math.cos(a) * 0.26 - 0.03), (0.18, 0.155, 0.18))
            for a in (2 * math.pi * i / 7 for i in range(7))], bola((0, 0.60, -0.03), (0.22, 0.13, 0.22))], 0.018, 5, 2000))
peca("chapeu_2", "roupa", torno([(0.43, 0.165), (0.462, 0.175), (0.462, 0.235), (0.43, 0.245)], (0, 0, -0.03), (1, 1, 0.97), 36))
peca("chapeu_3", "roupa", metade(bola((0, 0.16, -0.03), (0.488, 0.42, 0.472)), 0.18))
gomos = [caixa((math.sin(a) * 0.472, 0.19, math.cos(a) * 0.458 - 0.03), (0.09, 0.15, 0.05), 0.024, (0, a, 0))
         for a in (2 * math.pi * i / 34 for i in range(34))]
peca("chapeu_3", "barra", massa([torno([(0.40, 0.12), (0.475, 0.125), (0.475, 0.255), (0.40, 0.26)], (0, 0, -0.03), (1, 1, 0.97)), *gomos], 0.011, 2, 2600))
peca("chapeu_3", "branco", massa([bola((0, 0.64, -0.03), 0.095), *[bola((0.075 * math.sin(i * 2.4) * math.sqrt(1 - (i / 9 - 1) ** 2), 0.64 + 0.075 * (i / 9 - 1),
     0.075 * math.cos(i * 2.4) * math.sqrt(1 - (i / 9 - 1) ** 2) - 0.03), 0.045, sub=2) for i in range(1, 18)]], 0.011, 1, 900))
peca("chapeu_4", "escuro", tubo([(math.cos(a) * 0.51, math.sin(a) * 0.52 + 0.01, -0.02) for a in (math.pi * i / 8 for i in range(9))], 0.034, 4),
     *[bola((l * 0.485, -0.03, -0.01), (0.06, 0.145, 0.13), sub=3) for l in LADOS])
peca("chapeu_4", "roupa", *[bola((l * 0.53, -0.03, -0.01), (0.045, 0.105, 0.095), sub=3) for l in LADOS])
peca("chapeu_4", "escuro", tubo([(-0.5, -0.12, 0.06), (-0.44, -0.24, 0.26), (-0.27, -0.26, 0.40)], 0.013), bola((-0.25, -0.26, 0.41), (0.04, 0.028, 0.028), sub=2))
peca("chapeu_5", "amarelo", metade(bola((0, 0.15, -0.03), (0.50, 0.41, 0.49)), 0.17),
     massa([torno([(0.3, 0.155), (0.50, 0.15), (0.57, 0.17), (0.56, 0.195), (0.48, 0.21), (0.3, 0.21)], (0, 0, 0.0), (1, 1, 1.04), 40)], 0.012, 3, 1200),
     massa([tubo([(x, 0.16 + 0.425 * math.cos(b), -0.03 + 0.505 * math.sin(b)) for b in (-1.2 + 2.4 * i / 8 for i in range(9))], 0.045) for x in (-0.13, 0.13)]
           , 0.012, 3, 900))
coroa = [torno([(0.215, 0.0), (0.25, 0.0), (0.262, 0.11), (0.225, 0.11)], voltas=40)]
for i in range(6):
    a = 2 * math.pi * i / 6
    coroa.append(mecha([(math.sin(a) * 0.235, 0.08, math.cos(a) * 0.235), (math.sin(a) * 0.265, 0.23, math.cos(a) * 0.265)], [0.062, 0.014]))
o = massa(coroa, 0.01, 3, 1800)
j = juntar([bola((math.sin(2 * math.pi * i / 6) * 0.27, 0.25, math.cos(2 * math.pi * i / 6) * 0.27), 0.03, sub=2) for i in range(6)])
g = juntar([bola((math.sin(2 * math.pi * i / 6 + 0.52) * 0.255, 0.055, math.cos(2 * math.pi * i / 6 + 0.52) * 0.255), 0.03, sub=2) for i in range(6)])
for q in (o, j, g):
    q.data.transform(lugar((0, 0.43, 0.02), giro=(0.06, 0, -0.08)))
peca("chapeu_6", "amarelo", o)
peca("chapeu_6", "vermelho", j)
peca("chapeu_6", "azul", g)

# ---------------------------------------------------------------- rosto

aro = lambda l, g: argola((l * 0.155, -0.005, 0.425), 0.122, g, (1, 1, 1), (math.pi / 2, l * 0.2, 0))
haste = lambda l: tubo([(l * 0.275, 0.015, 0.395), (l * 0.40, 0.03, 0.24), (l * 0.462, 0.02, 0.0)], 0.0145, 4, 8)
ponte = lambda: tubo([(-0.036, 0.012, 0.445), (0, 0.026, 0.452), (0.036, 0.012, 0.445)], 0.014, 3, 8)
peca("rosto_1", "escuro", *[aro(l, 0.0165) for l in LADOS], *[haste(l) for l in LADOS], ponte())
peca("rosto_2", "escuro", massa([*[bola((l * 0.155, -0.012, 0.415), (0.14, 0.10, 0.035), (0, l * 0.28, 0)) for l in LADOS],
     tubo([(-0.24, 0.065, 0.40), (0, 0.062, 0.44), (0.24, 0.065, 0.40)], 0.024)], 0.009, 3, 1100), *[haste(l) for l in LADOS])
peca("rosto_2", "branco", *[bola((l * 0.155 - 0.05, 0.022, 0.449), (0.034, 0.011, 0.007), (0, l * 0.28, 0.55), 2) for l in LADOS])
peca("rosto_3", "cabelo", massa([mecha([(l * 0.01, -0.135, 0.415), (l * 0.09, -0.15, 0.405), (l * 0.17, -0.135, 0.37), (l * 0.205, -0.09, 0.345)],
     [0.034, 0.04, 0.026, 0.01], 0.85) for l in LADOS], 0.008, 3, 700))

# ---------------------------------------------------------------- corpo e roupas (origem no quadril)

PERFIL = [(0, -0.02), (0.15, -0.02), (0.255, 0.02), (0.285, 0.12), (0.272, 0.25), (0.235, 0.37), (0.175, 0.47), (0.115, 0.535), (0, 0.56)]


def corpo(folga=0.0, fino=False, perfil=PERFIL):
    p = [(r + folga * (r > 0), y) for r, y in perfil]
    return torno(p, s=(1, 1, 0.86), voltas=224 if fino else 60, passos=22 if fino else 6)


BASE = corpo(0, True)
frente = lambda z: z > 0
r_em = lambda x, z: math.hypot(x, z / 0.86)

# 0: moletom com capuz
peca("roupa_0", "roupa", corpo(0.004))
peca("roupa_0", "barra", pedaco(BASE, lambda x, y, z: 0.005 < y < 0.065, 0, 0.022, faces=900))
peca("roupa_0", "roupa", massa([
    argola((0, 0.485, -0.035), 0.165, 0.066, (1.08, 0.85, 0.92), (0.22, 0, 0)),
    mecha([(-0.13, 0.46, -0.15), (0, 0.40, -0.235), (0.13, 0.46, -0.15)], [0.09, 0.115, 0.09]),
], 0.013, 5, 1300))
peca("roupa_0", "barra", pedaco(BASE, lambda x, y, z: z > 0 and 0.085 < y < 0.215 and abs(x) < 0.155 - max(0, y - 0.14) * 0.75, 0.0, 0.026, faces=700))
peca("roupa_0", "branco", *[tubo([(l * 0.06, 0.445, 0.175), (l * 0.068, 0.37, 0.215), (l * 0.066, 0.295, 0.24)], 0.0125, 4, 8) for l in LADOS],
     *[bola((l * 0.066, 0.285, 0.243), (0.018, 0.024, 0.018), sub=2) for l in LADOS])
# 1: camiseta listrada
peca("roupa_1", "roupa", corpo(0.004))
peca("roupa_1", "branco", *[pedaco(BASE, lambda x, y, z, a=a: a < y < a + 0.052, 0.0, 0.013, 0.006, 7, 900) for a in (0.075, 0.185, 0.295)])
peca("roupa_1", "barra", argola((0, 0.485, 0), 0.155, 0.026, (1, 1, 0.88)))
# 2: chef, com avental
peca("roupa_2", "roupa", corpo(0.004))
peca("roupa_2", "branco", pedaco(BASE, lambda x, y, z: z > -0.06 and -0.01 < y < 0.235 or z > 0.05 and 0.2 < y < 0.40 and abs(x) < 0.145, 0.004, 0.018, faces=1500),
     *[pedaco(BASE, lambda x, y, z, l=l: abs(x - l * 0.125) < 0.021 and y > 0.36, 0.003, 0.018, faces=350) for l in LADOS])
peca("roupa_2", "barra", pedaco(BASE, lambda x, y, z: z > 0 and 0.055 < y < 0.15 and abs(x) < 0.095, 0.02, 0.014, faces=400),
     pedaco(BASE, lambda x, y, z: 0.215 < y < 0.25, 0.006, 0.022, faces=700))
peca("roupa_2", "vermelho", massa([argola((0, 0.485, 0.0), 0.15, 0.042, (1.05, 0.9, 0.95)), bola((0, 0.435, 0.185), (0.045, 0.045, 0.04)),
     *[mecha([(l * 0.01, 0.43, 0.19), (l * 0.05, 0.36, 0.225)], [0.03, 0.036], 1) for l in LADOS]], 0.011, 4, 1000))
# 3: terno e gravata
peca("roupa_3", "branco", corpo(0.0))
peca("roupa_3", "roupa", pedaco(BASE, lambda x, y, z: not (z > 0 and abs(x) < (y - 0.17) * 0.42 + 0.002) and y < 0.50, 0.0, 0.024, faces=2400))
peca("roupa_3", "barra", *[pedaco(BASE, lambda x, y, z, l=l: z > 0 and 0.185 < y < 0.49 and 0 < l * x - (y - 0.17) * 0.42 < 0.062 - abs(y - 0.35) * 0.22, 0.02, 0.018, faces=450) for l in LADOS])
peca("roupa_3", "vermelho", pedaco(BASE, lambda x, y, z: z > 0 and 0.17 < y < 0.42 and abs(x) < 0.018 + max(0, 0.42 - y) * 0.11, 0.002, 0.018, 0.007, 4, 500),
     bola((0, 0.435, 0.178), (0.034, 0.03, 0.024), sub=2))
peca("roupa_3", "branco", *[massa([mecha([(l * 0.02, 0.50, 0.15), (l * 0.09, 0.475, 0.16), (l * 0.12, 0.50, 0.09)], [0.022, 0.03, 0.026])], 0.009, 3, 260) for l in LADOS])
peca("roupa_3", "amarelo", *[bola((0, y, z), (0.02, 0.02, 0.012), sub=2) for y, z in ((0.12, 0.272), (0.05, 0.268))])
# 4: macacão
peca("roupa_4", "branco", corpo(0.0))
peca("roupa_4", "roupa", pedaco(BASE, lambda x, y, z: y < 0.235 or z > 0.02 and y < 0.375 and abs(x) < 0.15, 0.002, 0.024, faces=1900),
     *[pedaco(BASE, lambda x, y, z, l=l: abs(x - l * 0.115) < 0.026 and y > 0.2 and (z < 0 or y > 0.345), 0.004, 0.024, faces=600) for l in LADOS])
peca("roupa_4", "barra", pedaco(BASE, lambda x, y, z: z > 0 and 0.235 < y < 0.325 and abs(x) < 0.075, 0.022, 0.014, faces=350))
peca("roupa_4", "amarelo", *[bola((l * 0.115, 0.36, 0.206), (0.027, 0.027, 0.016), (-0.4, l * 0.4, 0), 2) for l in LADOS])
# 5: jaqueta aberta, com zíper
peca("roupa_5", "branco", corpo(0.0))
peca("roupa_5", "roupa", pedaco(BASE, lambda x, y, z: (z < 0 or abs(x) > 0.055) and 0.05 < y < 0.50, 0.002, 0.034, faces=2200))
peca("roupa_5", "escuro", pedaco(BASE, lambda x, y, z: (z < 0 or abs(x) > 0.055) and 0.0 < y < 0.06, 0.002, 0.03, faces=700),
     massa([mecha([(-0.10, 0.475, 0.155), (-0.18, 0.505, 0.0), (0, 0.515, -0.17), (0.18, 0.505, 0.0), (0.10, 0.475, 0.155)], [0.03, 0.04, 0.045, 0.04, 0.03], 1.2)], 0.011, 4, 700))
peca("roupa_5", "metal", *[pedaco(BASE, lambda x, y, z, l=l: z > 0 and 0.03 < y < 0.46 and 0.05 < l * x < 0.066, 0.02, 0.022, 0.007, 3, 260) for l in LADOS])
peca("roupa_5", "amarelo", bola((0.155, 0.32, 0.182), (0.04, 0.04, 0.014), (-0.3, 0.7, 0), 3))

# Acabamento: a barra na cintura, e o bolso no peito da camiseta.
for i in (1, 2, 4):
    peca(f"roupa_{i}", "barra", pedaco(BASE, lambda x, y, z: -0.005 < y < 0.03, 0.006, 0.02, faces=700))
peca("roupa_1", "barra", pedaco(BASE, lambda x, y, z: z > 0 and 0.365 < y < 0.42 and 0.05 < x < 0.13, 0.014, 0.012, faces=300))
peca("roupa_1", "branco", bola((0.09, 0.405, 0.205), (0.014, 0.014, 0.01), sub=2))

# ---------------------------------------------------------------- costas

peca("costas_1", "amarelo", caixa((0, 0.26, -0.335), (0.38, 0.42, 0.2), 0.085, seg=5))
peca("costas_1", "barra", caixa((0, 0.17, -0.445), (0.27, 0.2, 0.08), 0.036, seg=4),
     tubo([(-0.06, 0.46, -0.33), (0, 0.52, -0.33), (0.06, 0.46, -0.33)], 0.018))
peca("costas_1", "alca", *[pedaco(BASE, lambda x, y, z, l=l: abs(x - l * 0.15) < 0.026 and y > 0.12, 0.018, 0.024, faces=600) for l in LADOS])
capa = bmesh.new()
bmesh.ops.create_grid(capa, x_segments=40, y_segments=24, size=1)
for v in capa.verts:
    a, t = v.co.x * (1.45 + 0.1 * v.co.y), (1 - v.co.y) / 2
    r = 0.20 + 0.27 * t ** 0.8 + 0.022 * t * math.cos(a * 9)
    v.co = (math.sin(a) * r, 0.49 - 0.70 * t, -math.cos(a) * r * 0.92 - 0.02)
peca("costas_2", "vermelho", massa([modificar(objeto(capa), ("SOLIDIFY", dict(thickness=0.03, offset=0)))], 0.011, 4, 2200),
     massa([argola((0, 0.485, -0.01), 0.175, 0.036, (1.04, 1, 0.95), (0.1, 0, 0))], 0.011, 2, 700))
peca("costas_2", "amarelo", *[bola((l * 0.10, 0.462, 0.168), (0.034, 0.034, 0.02), sub=2) for l in LADOS])

# ---------------------------------------------------------------- braços, pernas, mãos e pés

peca("braco_longo", "roupa", torno([(0, -0.09), (0.07, -0.05), (0.088, 0.1), (0.082, 0.5), (0.08, 0.9), (0.06, 1.0), (0, 1.02)], voltas=36))
peca("braco_curto", "roupa", torno([(0, -0.09), (0.075, -0.05), (0.096, 0.1), (0.104, 0.42), (0.096, 0.46), (0.05, 0.44), (0, 0.44)], voltas=36))
peca("braco_curto", "pele", torno([(0, 0.2), (0.066, 0.3), (0.062, 0.7), (0.06, 0.95), (0, 1.02)], voltas=32))
peca("perna", "calca", torno([(0, -0.05), (0.085, 0.0), (0.098, 0.2), (0.095, 0.7), (0.104, 0.9), (0.104, 1.0), (0.09, 1.04), (0, 1.04)], voltas=36))
peca("braco_longo", "barra", torno([(0.066, 0.84), (0.09, 0.855), (0.087, 0.93), (0.062, 0.945)], voltas=32, passos=2))
peca("perna", "calca", torno([(0.09, 0.86), (0.114, 0.875), (0.114, 0.95), (0.092, 0.965)], voltas=32, passos=2))
for nome, l in (("mao_e", -1), ("mao_d", 1)):
    peca(nome, "pele", massa([
        bola((0, 0, 0), (0.082, 0.08, 0.07)),
        *[mecha([(l * x, -0.03, 0.012), (l * x * 1.1, -0.08, 0.024), (l * x * 1.16, y, 0.04)], [0.025, 0.022, 0.019]) for x, y in ((-0.052, -0.106), (-0.017, -0.118), (0.019, -0.114), (0.054, -0.098))],
        mecha([(-l * 0.045, 0.02, 0.04), (-l * 0.085, -0.01, 0.075)], [0.034, 0.029]),
    ], 0.0055, 3, 1800))
    peca(nome, "punho", argola((0, 0.068, -0.004), 0.058, 0.026, voltas=20, secao=8))
# Sola colada no formato do pé, em vez de uma placa.
planta = lambda f: [bola((0, 0, 0.115), (0.102 * f, 0.05, 0.12 * f)), bola((0, 0, -0.045), (0.088 * f, 0.05, 0.10 * f)), bola((0, 0, 0.03), (0.09 * f, 0.05, 0.12 * f))]
sola = massa(planta(1.04), 0.009, 3, 700, [caixa((0, -0.13, 0), (1, 0.2, 1), 0.001), caixa((0, 0.12, 0), (1, 0.2, 1), 0.001)])
sola.data.transform(lugar((0, -0.05, 0), (1, 1.35, 1)))
peca("pe", "branco", sola)
peca("pe", "tenis", massa([bola((0, 0.0, 0.11), (0.092, 0.068, 0.108)), bola((0, 0.012, -0.04), (0.084, 0.088, 0.092)), bola((0, 0.03, 0.03), (0.082, 0.075, 0.09)),
     argola((0, 0.082, -0.04), 0.062, 0.026)], 0.007, 4, 1900, [caixa((0, -0.15, 0), (1, 0.2, 1), 0.001)]))
peca("pe", "branco", *[tubo([(-0.045, 0.074 - 0.02 * i, 0.075 + 0.036 * i), (0, 0.094 - 0.02 * i, 0.08 + 0.036 * i), (0.045, 0.074 - 0.02 * i, 0.075 + 0.036 * i)], 0.0095, 3, 7) for i in range(3)],
     bola((0, -0.012, 0.185), (0.066, 0.042, 0.048), sub=3))
peca("pe", "tenis", caixa((0, 0.095, -0.108), (0.04, 0.05, 0.02), 0.008))

# ---------------------------------------------------------------- armário (origem no chão, encostado atrás)

peca("armario", "madeira",
     caixa((0, 1.26, -0.42), (2.0, 2.2, 0.08), 0.03), *[caixa((l * 0.97, 1.26, 0), (0.12, 2.24, 0.92), 0.04) for l in LADOS],
     caixa((0, 0.2, 0), (2.06, 0.16, 0.96), 0.05), caixa((0, 2.4, 0), (2.2, 0.16, 1.04), 0.06),
     massa([bola((0, 2.46, 0.0), (0.72, 0.26, 0.36))], 0.03, 4, 700, [caixa((0, 2.2, 0), (3, 0.5, 3), 0.001)]),
     *[torno([(0.05, 0), (0.075, 0.03), (0.09, 0.1), (0.07, 0.14)], (l * 0.88, 0, z), voltas=16) for l in LADOS for z in (-0.32, 0.32)])
peca("armario", "fundo", caixa((0, 1.28, -0.36), (1.84, 2.08, 0.05), 0.01), caixa((0, 0.66, 0), (1.84, 0.05, 0.8), 0.015))
peca("armario", "metal", tubo([(-0.92, 2.1, 0), (0.92, 2.1, 0)], 0.028))
estrela = bmesh.new()
pts = [estrela.verts.new((math.sin(math.pi * i / 5) * (0.17 if i % 2 == 0 else 0.08), 2.58 + math.cos(math.pi * i / 5) * (0.17 if i % 2 == 0 else 0.08), 0.33)) for i in range(10)]
f = estrela.faces.new(pts)
e2 = bmesh.ops.extrude_face_region(estrela, geom=[f])
bmesh.ops.translate(estrela, verts=[v for v in e2["geom"] if isinstance(v, bmesh.types.BMVert)], vec=(0, 0, 0.09))
bmesh.ops.recalc_face_normals(estrela, faces=estrela.faces)
peca("armario", "amarelo", massa([objeto(estrela)], 0.012, 3, 700))
for i, (x, tinta) in enumerate(((-0.62, "vermelho"), (-0.24, "azul"), (0.14, "amarelo"), (0.52, "verde"))):
    v = massa([bola((x, 1.5, 0), (0.12, 0.36, 0.27)), bola((x, 1.76, 0), (0.11, 0.1, 0.33))], 0.025, 4, 420)
    peca("armario", tinta, v)
    peca("armario", "metal", tubo([(x, 1.85, 0), (x, 1.98, 0.0), (x, 2.12, 0.03)], 0.014, 3, 7))
peca("armario", "claro", caixa((-0.5, 0.79, 0.02), (0.55, 0.2, 0.5), 0.04))
peca("armario", "rosa", caixa((0.45, 0.76, 0.02), (0.5, 0.14, 0.46), 0.04), caixa((0.45, 0.9, 0.02), (0.44, 0.12, 0.42), 0.04))
# Porta com dobradiça na origem, abrindo para a direita.
peca("porta", "madeira", caixa((0.5, 1.28, 0), (0.98, 2.04, 0.08), 0.03))
peca("porta", "painel", caixa((0.5, 1.72, 0.035), (0.72, 0.9, 0.05), 0.03), caixa((0.5, 0.72, 0.035), (0.72, 0.72, 0.05), 0.03),
     caixa((0.5, 1.72, -0.035), (0.72, 0.9, 0.05), 0.03), caixa((0.5, 0.72, -0.035), (0.72, 0.72, 0.05), 0.03))
peca("porta", "amarelo", *[bola((0.9, 1.2, l * 0.075), 0.045, sub=2) for l in LADOS])

# ---------------------------------------------------------------- móveis de cada tipo de sala

peca("megafone", "vermelho", torno([(0.10, 0), (0.13, 0.05), (0.17, 0.3), (0.30, 0.62), (0.46, 0.8), (0.47, 0.84), (0.42, 0.83), (0.12, 0.35), (0, 0.33)], (0, 1.05, -0.3), giro=(1.2, 0, 0)))
peca("megafone", "branco", torno([(0, -0.08), (0.15, -0.08), (0.17, 0), (0.15, 0.08), (0, 0.08)], (0, 1.05, -0.32), giro=(1.2, 0, 0)), argola((0, 1.35, 0.46), 0.46, 0.035, giro=(1.2, 0, 0)))
peca("megafone", "escuro", torno([(0.0, 0), (0.45, 0), (0.45, 0.06), (0.08, 0.12), (0.055, 0.5), (0.055, 1.0), (0, 1.0)], passos=2), tubo([(0, 1.0, -0.2), (0, 0.8, -0.26)], 0.05))
peca("camera", "escuro", caixa((0, 1.5, 0), (0.62, 0.44, 0.36), 0.07), torno([(0, 0), (0.17, 0), (0.17, 0.2), (0.14, 0.22), (0, 0.18)], (0, 1.5, 0.16), giro=(math.pi / 2, 0, 0), passos=2),
     *[tubo([(0, 1.26, 0), (math.sin(a) * 0.45, 0.03, math.cos(a) * 0.45)], 0.035) for a in (0.5, 2.6, 4.7)], caixa((-0.05, 1.77, 0), (0.26, 0.12, 0.2), 0.03))
peca("camera", "azul", bola((0, 1.5, 0.35), (0.11, 0.11, 0.03), sub=3))
peca("camera", "vermelho", bola((0.23, 1.64, 0.18), 0.03, sub=2))
peca("cavalete", "madeira", *[tubo([(l * 0.62, 0.03, 0.16), (l * 0.4, 2.0, -0.12)], 0.045) for l in LADOS], tubo([(0, 0.03, -0.55), (0, 1.9, -0.14)], 0.045), caixa((0, 0.72, 0.1), (1.3, 0.08, 0.16), 0.03))
peca("cavalete", "claro", caixa((0, 1.32, 0.03), (1.5, 1.1, 0.06), 0.03, (-0.13, 0, 0)))
for i, (h, c) in enumerate(((0.28, "azul"), (0.45, "verde"), (0.62, "amarelo"), (0.82, "vermelho"))):
    peca("cavalete", c, caixa((-0.48 + i * 0.32, 0.87 + h / 2, 0.095 - (0.87 + h / 2 - 1.32) * 0.13), (0.2, h, 0.05), 0.02, (-0.13, 0, 0)))
peca("celular", "escuro", caixa((0, 1.12, 0), (1.08, 1.96, 0.16), 0.075, (-0.1, 0, 0), 5), torno([(0, 0), (0.55, 0), (0.55, 0.08), (0.3, 0.2), (0, 0.2)], passos=2))
peca("celular", "tela", caixa((0, 1.13, 0.07), (0.94, 1.76, 0.05), 0.02, (-0.1, 0, 0)))
for i, c in enumerate(("vermelho", "amarelo", "verde", "azul", "rosa", "claro", "amarelo", "vermelho", "azul")):
    y = 1.72 - (i // 3) * 0.32
    peca("celular", c, caixa(((i % 3 - 1) * 0.29, y, 0.108 - (y - 1.12) * 0.1), (0.21, 0.21, 0.05), 0.022, (-0.1, 0, 0)))
peca("celular", "claro", caixa((0, 0.47, 0.172), (0.76, 0.24, 0.04), 0.018, (-0.1, 0, 0)))
peca("fliperama", "roupa", *[caixa((l * 0.44, 0.95, 0), (0.09, 1.9, 0.86), 0.04) for l in LADOS], caixa((0, 0.42, 0.02), (0.84, 0.8, 0.74), 0.03), caixa((0, 1.79, 0.06), (0.84, 0.24, 0.72), 0.05))
peca("fliperama", "escuro", caixa((0, 1.35, -0.08), (0.84, 0.75, 0.5), 0.03), caixa((0, 0.88, 0.26), (0.84, 0.1, 0.5), 0.03, (0.16, 0, 0)))
peca("fliperama", "tela", caixa((0, 1.36, 0.18), (0.68, 0.52, 0.05), 0.02, (-0.16, 0, 0)))
peca("fliperama", "amarelo", caixa((0, 1.79, 0.43), (0.7, 0.14, 0.04), 0.015), bola((0.12, 0.96, 0.33), (0.04, 0.03, 0.04), sub=2))
peca("fliperama", "vermelho", bola((-0.2, 1.1, 0.27), 0.055, sub=2), bola((0.24, 0.95, 0.38), (0.04, 0.03, 0.04), sub=2))
peca("fliperama", "metal", tubo([(-0.2, 0.93, 0.27), (-0.2, 1.08, 0.27)], 0.018, 2, 8))
peca("caixas", "papelao", caixa((-0.35, 0.33, 0), (0.78, 0.64, 0.7), 0.025), caixa((0.5, 0.26, 0.08), (0.66, 0.5, 0.6), 0.025, (0, 0.2, 0)), caixa((-0.2, 0.89, -0.02), (0.58, 0.46, 0.54), 0.025, (0, -0.25, 0)))
peca("caixas", "claro", caixa((-0.35, 0.33, 0), (0.14, 0.655, 0.715), 0.01), caixa((0.5, 0.26, 0.08), (0.12, 0.515, 0.615), 0.01, (0, 0.2, 0)), caixa((-0.2, 0.89, -0.02), (0.11, 0.475, 0.555), 0.01, (0, -0.25, 0)))
peca("carrinho", "vermelho", tubo([(-0.62, 1.05, 0), (-0.5, 0.92, 0), (-0.36, 0.42, 0), (0.5, 0.42, 0)], 0.035), tubo([(-0.62, 1.05, -0.28), (-0.62, 1.05, 0.28)], 0.045))
peca("carrinho", "metal", *[tubo([(-0.48, y, z), (0.62, y + 0.05, z)], 0.02, 2, 8) for y in (0.55, 0.7, 0.85) for z in (-0.3, 0.3)],
     *[tubo([(x, 0.5, z), (x * 1.06, 0.92, z)], 0.02, 2, 8) for x in (-0.44, -0.1, 0.24, 0.58) for z in (-0.3, 0.3)],
     *[tubo([(0.6, y, -0.3), (0.62, y, 0.3)], 0.02, 2, 8) for y in (0.55, 0.72, 0.9)], caixa((0.06, 0.5, 0), (1.08, 0.04, 0.6), 0.015))
peca("carrinho", "escuro", *[bola((x, 0.09, z), (0.09, 0.09, 0.045), sub=2) for x in (-0.36, 0.5) for z in (-0.24, 0.24)], *[tubo([(x, 0.1, z), (x, 0.48, z)], 0.022, 2, 8) for x in (-0.36, 0.5) for z in (-0.24, 0.24)])
peca("carrinho", "azul", caixa((-0.18, 0.72, 0), (0.36, 0.42, 0.4), 0.03))
peca("carrinho", "amarelo", caixa((0.27, 0.66, 0.03), (0.36, 0.3, 0.4), 0.03, (0, 0.3, 0)))

# ---------------------------------------------------------------- pacotes

PACOTES = sys.argv[sys.argv.index("--") + 3]
KAY = glob.glob(f"{PACOTES}/kaykit/*/Characters/gltf")[0]
BITS = glob.glob(f"{PACOTES}/restaurante/*/Assets/gltf")[0]
FLORESTA = glob.glob(f"{PACOTES}/floresta/*/Assets/gltf")[0]
KENNEY = f"{PACOTES}/kenney/Models/GLTF format"
IMAGENS = {}


def pixels(img):
    if img.name not in IMAGENS:
        a = np.empty(len(img.pixels), np.float32)
        img.pixels.foreach_get(a)
        IMAGENS[img.name] = a.reshape(img.size[1], img.size[0], 4)[:, :, :3]
    return IMAGENS[img.name]


def viva(cor):
    """Um pouco mais claro e saturado, para combinar com o resto."""
    c = np.clip(cor, 0, 1) ** 0.78
    m = c.mean(axis=-1, keepdims=True)
    return np.clip(m + (c - m) * 1.18, 0, 1)


def trazer(arquivo, imagem=None):
    """Importa e devolve {nome: objeto}, já com y para cima e a cor em cada canto."""
    antes = set(bpy.data.objects)
    (bpy.ops.import_scene.fbx if arquivo.endswith("fbx") else bpy.ops.import_scene.gltf)(filepath=arquivo)
    novos = [o for o in bpy.data.objects if o not in antes]
    feitos = {}
    vira = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))
    for o in novos:
        if o.type != "MESH" or o.name.startswith("Icosphere"):
            continue
        me = o.data.copy()
        me.transform(vira @ o.matrix_world)
        n = bpy.data.objects.new(o.name, me)
        COL.objects.link(n)
        n["img"] = imagem or next((x.image.name for m in me.materials if m and m.use_nodes for x in m.node_tree.nodes if x.type == "TEX_IMAGE" and x.image), "")
        feitos[o.name.split(".")[0]] = n
    for o in novos:
        bpy.data.objects.remove(o)
    return feitos


def pintar(o):
    me = o.data
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers[0].data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) % 1.0
    img = pixels(bpy.data.images[o["img"]])
    h, w = img.shape[:2]
    cor = viva(img[np.minimum((uv[:, 1] * h).astype(int), h - 1), np.minimum((uv[:, 0] * w).astype(int), w - 1)])
    at = me.color_attributes.new("Cor", "FLOAT_COLOR", "CORNER")
    at.data.foreach_set("color", np.hstack([cor, np.ones((len(cor), 1))]).astype(np.float32).ravel())
    return cor


def arredondar(o):
    """O pacote é de poucos polígonos: solda e subdivide, para ficar redondo como o resto."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0008)
    bm.to_mesh(o.data)
    bm.free()
    o.modifiers.new("s", "SUBSURF").levels = 1
    bpy.context.view_layer.update()
    novo = bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    o.modifiers.clear()
    o.data = novo
    return o


def filtrar(o, quero):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not quero(f)], context="FACES")
    n = bpy.data.objects.new("f", bpy.data.meshes.new("f"))
    COL.objects.link(n)
    bm.to_mesh(n.data)
    bm.free()
    return n


def mudar(o, f):
    for v in o.data.vertices:
        v.co = f(*v.co)
    return o


def sem_pele(nome, o, tom, f):
    """Separa a pele, que acompanha a cor do boneco, do resto da roupa."""
    mudar(o, f)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    cl = bm.loops.layers.float_color["Cor"]
    pele = {fc.index for fc in bm.faces if (sum((Vector(l[cl][:3]) for l in fc.loops), Vector()) / len(fc.loops) - tom).length < 0.16}
    bm.free()
    if tom.length and pele and len(pele) < len(o.data.polygons):
        peca(nome, "pele", filtrar(o, lambda fc: fc.index in pele))
        o = filtrar(o, lambda fc: fc.index not in pele)
    peca(nome, "#", o)


# Fantasias inteiras: corpo, braço e bota, na ordem em que o armário as guarda.
K = 0.70
maga = trazer(f"{KAY}/Mage.glb")
mao = maga["Mage_ArmLeft"]
cor_da_mao = pintar(mao)
TOM = Vector(np.mean([cor_da_mao[li] for p in mao.data.polygons if p.center.x > 0.9 for li in p.loop_indices], axis=0).tolist())
for indice, arq, chapeu in ((6, "Knight", ("Helmet", "HelmetVisor")), (7, "Mage", ("Hat",)), (8, "Ranger", ()), (9, "Rogue_Hooded", ()), (10, "Barbarian", ("BearHat",))):
    p = {k.split("_", 1)[1]: v for k, v in trazer(f"{KAY}/{arq}.glb").items()}
    for o in p.values():
        arredondar(o)
        pintar(o)
    tom = TOM if indice not in (6, 8) else Vector((0, 0, 0))
    sem_pele(f"roupa_{indice}", p["Body"], tom, lambda x, y, z: (x * K, (y - 0.40) * K * 0.93, z * K))
    braco = filtrar(p["ArmLeft"], lambda f: 0.17 < f.calc_center_median().x < 0.80)
    sem_pele(f"braco_{indice}", braco, tom, lambda x, y, z: ((y - 1.1) * 0.66, (x - 0.21) / 0.575, z * 0.66))
    bota = filtrar(p["LegLeft"], lambda f: f.calc_center_median().y < 0.30)
    sem_pele(f"pe_{indice}", bota, Vector((0, 0, 0)), lambda x, y, z: ((x - 0.17) * 0.74, y * 0.72 - 0.095, z * 0.70 - 0.012))
    if indice == 6:
        # A viseira fica levantada, para o rosto aparecer.
        for k in chapeu:
            peca("chapeu_7", "#", mudar(p[k], lambda x, y, z: (x * 0.90, (y - 1.70) * 0.86, z * 0.88 - 0.02)))
    elif indice == 7:
        peca("chapeu_8", "#", mudar(p["Hat"], lambda x, y, z: (x * 0.80, (y - 1.46) * 0.80 - 0.07 + z * 0.06, z * 0.82)))
    elif indice == 10:
        peca("chapeu_9", "#", mudar(p["BearHat"], lambda x, y, z: (x * 0.91, (y - 1.64) * 0.88, z * 0.89)))
    elif indice == 8:
        peca("costas_3", "#", mudar(p["Quiver"], lambda x, y, z: (x * K, (y - 0.40) * K * 0.93, z * K - 0.05)))


def bits(nome, destino, c, giro=0.0, k=0.85):
    for o in trazer(f"{BITS}/{nome}.gltf").values():
        pintar(o)
        o.data.transform(lugar(c, (k, k, k), (0, giro, 0)))
        peca(destino, "#", o)


def floresta(nome, c, giro=0.0, k=1.0):
    for o in trazer(f"{FLORESTA}/{nome}_Color1.gltf").values():
        if not nome.startswith("Rock"):
            arredondar(o)
        pintar(o)
        o.data.transform(lugar(c, (k, k, k), (0, giro, 0)))
        peca("jardim", "#", o)


def movel(nome, destino, tintas, c, giro=0.0, k=1.0, largo=1.0):
    """Peça do Kenney: cada material dela vira uma cor nossa, com as quinas arredondadas."""
    for o in trazer(f"{KENNEY}/{nome}.glb").values():
        co = [v.co for v in o.data.vertices]
        meio = [(min(v[e] for v in co) + max(v[e] for v in co)) / 2 for e in (0, 2)]
        o.data.transform(lugar(c, (k * largo, k, k * largo), (0, giro, 0)) @ Matrix.Translation((-meio[0], 0, -meio[1])))
        for i, m in enumerate(o.data.materials):
            q = filtrar(o, lambda f: f.material_index == i)
            bm = bmesh.new()
            bm.from_mesh(q.data)
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0008)
            bm.to_mesh(q.data)
            bm.free()
            b = q.modifiers.new("b", "BEVEL")
            b.width, b.segments, b.limit_method, b.angle_limit = 0.018, 2, "ANGLE", 0.35
            q.modifiers.new("s", "SUBSURF").levels = 1
            bpy.context.view_layer.update()
            novo = bpy.data.meshes.new_from_object(q.evaluated_get(bpy.context.evaluated_depsgraph_get()))
            q.modifiers.clear()
            q.data = novo
            peca(destino, tintas[m.name.split(".")[0]], q)


# ---------------------------------------------------------------- a sala

# A ala da direita, com o pebolim e o debate, começa em x = 8,5.
ESQUERDA, DIREITA = -8.5, 13.5
LARGURA, CENTRO = DIREITA - ESQUERDA, (DIREITA + ESQUERDA) / 2
# Onde começa e acaba a passagem para a varanda, contando da borda da frente.
PORTA = (4.95, 3.35)


def casco(nome, fundo):
    """Base, piso de tábuas e paredes, para 2 a 5 fileiras de mesas. O chão é separado: ele não aparece no próprio reflexo."""
    chao = nome.replace("casco", "chao")
    peca(chao, "base", caixa((CENTRO, -0.38, 0), (LARGURA + 0.9, 0.62, fundo + 0.9), 0.2, seg=5))
    linhas = round(fundo / 0.72)
    prof = fundo / linhas
    for tom in range(3):
        tabuas = []
        for l in range(linhas):
            x = ESQUERDA - (l * 1.37) % 2.6
            c = 0
            while x < DIREITA:
                a, b = max(x, ESQUERDA), min(x + 2.6, DIREITA)
                if (l * 5 + c * 7) % 3 == tom and b - a > 0.05:
                    bm = bmesh.new()
                    n = max(1, round((b - a) / 0.3))
                    bmesh.ops.create_grid(bm, x_segments=n, y_segments=3, size=0.5)
                    bm.transform(Matrix(((b - a - 0.018, 0, 0, (a + b) / 2), (0, 0, 1, 0), (0, -(prof - 0.018), 0, (l + 0.5) * prof - fundo / 2), (0, 0, 0, 1))))
                    tabuas.append(objeto(bm))
                x += 2.6
                c += 1
        peca(chao, f"piso{tom + 1}", juntar(tabuas))
    peca(chao, "fresta", caixa((CENTRO, -0.03, 0), (LARGURA, 0.04, fundo), 0.005))
    zf = -fundo / 2 - 0.15
    muro = lambda c, s: massa_reta(c, s)
    # A parede da direita tem a passagem para a varanda.
    lados = ((-fundo / 2 + 0.02, fundo / 2 - PORTA[0]), (fundo / 2 - PORTA[1], fundo / 2 + 0.02))
    peca(nome, "parede", muro((CENTRO, 1.5, zf), (LARGURA + 0.6, 3.1, 0.3)), muro((ESQUERDA - 0.15, 0.45, 0.02), (0.3, 1.0, fundo)), *[muro((DIREITA + 0.15, 0.45, (a + b) / 2), (0.3, 1.0, b - a)) for a, b in lados])
    peca(nome, "claro", caixa((CENTRO, 3.1, zf), (LARGURA + 0.72, 0.18, 0.44), 0.08), caixa((CENTRO, 0.11, zf + 0.19), (LARGURA, 0.22, 0.09), 0.03),
         caixa((ESQUERDA - 0.15, 1.0, 0.02), (0.44, 0.16, fundo + 0.1), 0.07), *[caixa((DIREITA + 0.15, 1.0, (a + b) / 2), (0.44, 0.16, b - a + 0.08), 0.07) for a, b in lados],
         *[caixa((DIREITA + 0.15, 0.52, fundo / 2 - z), (0.38, 1.06, 0.14), 0.05) for z in PORTA])
    peca(nome, "madeira", caixa((DIREITA + 0.16, -0.035, fundo / 2 - sum(PORTA) / 2), (0.62, 0.08, PORTA[0] - PORTA[1]), 0.03))


def massa_reta(c, s, passo=0.35):
    """Bloco com muitos pontos, para receber as sombras gravadas."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1, matrix=Matrix.Diagonal((*s, 1)))
    for eixo in range(3):
        n = int(s[eixo] / passo)
        for i in range(1, n):
            v = [0, 0, 0]
            v[eixo] = -s[eixo] / 2 + s[eixo] * i / n
            no = [0, 0, 0]
            no[eixo] = 1
            bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=v, plane_no=no)
    o = objeto(bm)
    for p in o.data.polygons:
        p.use_smooth = False
    o.data.transform(lugar(c))
    o["plano"] = True
    return o


casco("casco_2", 11.2)
casco("casco_3", 14.2)
casco("casco_4", 17.2)
casco("casco_5", 20.2)

# Encostados na parede do fundo (z = 0 é a parede).
N = "sala_fundo"
peca(N, "madeira", caixa((-2.4, 1.78, 0.06), (4.2, 1.85, 0.12), 0.05), caixa((-2.4, 0.83, 0.14), (3.2, 0.07, 0.2), 0.03))
peca(N, "branco", caixa((-2.4, 1.78, 0.11), (3.92, 1.58, 0.06), 0.02))
# Os papéis são as tarefas de verdade: sala/mural.gd.
peca(N, "vermelho", caixa((-3.2, 0.89, 0.16), (0.2, 0.05, 0.05), 0.02))
peca(N, "azul", caixa((-2.9, 0.89, 0.16), (0.2, 0.05, 0.05), 0.02))
JANELAS = (1.35, 11.6)
peca(N, "claro", *[caixa((x, 1.98, 0.05), (1.9, 1.5, 0.16), 0.06, seg=4) for x in JANELAS], *[caixa((x, 1.2, 0.16), (2.1, 0.1, 0.32), 0.04) for x in JANELAS])
peca(N, "ceu", *[caixa((x, 1.98, 0.13), (1.62, 1.22, 0.04), 0.01) for x in JANELAS])
peca(N, "claro", *[c for x in JANELAS for c in (caixa((x, 1.98, 0.17), (0.08, 1.22, 0.06), 0.02), caixa((x, 1.98, 0.17), (1.62, 0.07, 0.06), 0.02))])
for x, img in ((-5.15, 0),):
    peca(N, "madeira", caixa((x, 1.98, 0.04), (0.74, 0.94, 0.07), 0.025))
    peca(N, "claro", caixa((x, 1.98, 0.07), (0.6, 0.8, 0.04), 0.01))
    peca(N, "verde", massa([bola((x - 0.1, 1.72, 0.09), (0.26, 0.16, 0.015)), bola((x + 0.14, 1.7, 0.09), (0.24, 0.12, 0.015))], 0.012, 2, 260, [caixa((x, 1.45, 0.1), (1, 0.28, 0.3), 0.001)]))
    peca(N, "amarelo", bola((x + 0.1, 2.12, 0.09), (0.1, 0.1, 0.012), sub=3))
# Cozinha do Restaurant Bits.
bits("kitchencounter_sink_backsplash", N, (4.02, 0, 0.86))
bits("stove_multi_decorated", N, (5.72, 0, 0.86))
bits("extractorhood", N, (5.72, 0.28, 0.02), k=0.72)
bits("kitchencabinet", N, (3.7, 0.55, 0.02), k=0.68)
bits("mug_full" if os.path.exists(f"{BITS}/mug_full.gltf") else "jar_A_medium", N, (3.35, 0.86, 0.5), 0.4)

# Meio da sala (z = 0 é o centro).
N = "sala_meio"
peca(N, "tapete_borda", torno([(0, 0), (2.0, 0), (2.05, 0.02), (2.0, 0.036), (0, 0.036)], (5.7, 0, 0.35), voltas=96, passos=2))
peca(N, "tapete", torno([(0, 0.02), (1.80, 0.02), (1.84, 0.04), (1.80, 0.052), (0, 0.052)], (5.7, 0, 0.35), voltas=96, passos=2))
peca(N, "madeira", torno([(0, 0), (0.53, 0), (0.57, 0.03), (0.57, 0.08), (0.53, 0.11), (0, 0.11)], (5.55, 0.38, 0.35), voltas=64, passos=3))
peca(N, "escuro", torno([(0, 0), (0.26, 0), (0.24, 0.05), (0.07, 0.1), (0.08, 0.3), (0.16, 0.38), (0, 0.38)], (5.55, 0.04, 0.35)))
bits("food_burger", N, (5.42, 0.49, 0.25), 0.4, 0.34)
bits("mug_full" if os.path.exists(f"{BITS}/mug_full.gltf") else "pot_A", N, (5.78, 0.49, 0.5), 0.8, 0.3)
# Estante de livros.
peca(N, "madeira", caixa((-8.32, 0.95, 0), (0.08, 1.9, 1.96), 0.03), *[caixa((-8.08, 0.95, l * 0.98), (0.56, 1.9, 0.1), 0.035) for l in LADOS], *[caixa((-8.08, y, 0), (0.56, 0.09, 1.92), 0.03) for y in (0.12, 0.7, 1.28, 1.88)])
semente = 5
for prat, y0 in enumerate((0.165, 0.745, 1.325)):
    z = -0.86
    while z < 0.72:
        semente = semente * 1103515245 + 12345 & 0x7FFFFFFF
        g, h = 0.09 + (semente >> 8) % 7 * 0.012, 0.32 + (semente >> 12) % 5 * 0.028
        cor = ("vermelho", "azul", "verde", "amarelo", "roxo", "rosa", "turquesa")[(semente >> 16) % 7]
        peca(N, cor, caixa((-8.03, y0 + h / 2, z + g / 2), (0.34, h, g - 0.012), 0.018, seg=2))
        z += g

# Frente (z = 0 é a borda da frente).
N = "sala_frente"
peca(N, "tapete2_borda", torno([(0, 0), (1.92, 0), (1.96, 0.02), (1.92, 0.036), (0, 0.036)], (-2.4, 0, -2.15), (1.25, 1, 0.98), 96, 2))
peca(N, "tapete2", torno([(0, 0.02), (1.74, 0.02), (1.78, 0.04), (1.74, 0.052), (0, 0.052)], (-2.4, 0, -2.15), (1.25, 1, 0.98), 96, 2))
peca(N, "madeira", torno([(0, 0), (0.9, 0), (0.96, 0.03), (0.96, 0.09), (0.9, 0.12), (0, 0.12)], (-2.4, 0.67, -2.15), (1.25, 1, 0.85), 72, 3))
peca(N, "claro", torno([(0, 0), (0.46, 0), (0.42, 0.07), (0.14, 0.16), (0.13, 0.5), (0.26, 0.66), (0, 0.66)], (-2.4, 0.03, -2.15), voltas=48))
for dx, dz, c in ((-1.0, -1.08, "azul"), (1.0, -1.08, "amarelo"), (-1.0, 1.08, "rosa"), (1.0, 1.08, "verde")):
    peca(N, "claro", torno([(0, 0), (0.22, 0), (0.2, 0.04), (0.1, 0.1), (0.1, 0.2), (0.24, 0.28), (0, 0.28)], (-2.4 + dx, 0.03, -2.15 + dz)))
    peca(N, c, torno([(0, 0), (0.28, 0), (0.32, 0.05), (0.31, 0.1), (0.24, 0.13), (0, 0.125)], (-2.4 + dx, 0.3, -2.15 + dz)))
for dx, dz, g in ((-0.5, 0.1, 0.3), (0.12, -0.28, -0.2), (0.55, 0.18, 0.5)):
    peca(N, "branco", caixa((-2.4 + dx, 0.8, -2.15 + dz), (0.34, 0.02, 0.44), 0.006, (0, g, 0)))
    peca(N, "metal", *[caixa((-2.4 + dx, 0.813, -2.15 + dz + k * 0.07 - 0.1), (0.22, 0.004, 0.018), 0.001, (0, g, 0)) for k in range(3)])
bits("pot_A_stew", N, (-2.42, 0.79, -1.86), 0.3, 0.32)
bits("food_burger", N, (-1.95, 0.79, -2.45), 0.3, 0.25)

for i, (x, z) in enumerate(((12.9, -0.75), (-7.95, -0.75))):
    for v, (cx, y, cz, r) in enumerate(((0, 0.98, 0, 0.40), (-0.25, 0.78, 0.13, 0.29), (0.26, 0.83, 0.09, 0.28), (0.03, 1.33, -0.03, 0.28), (0.02, 0.8, -0.24, 0.28))):
        folhas = [bola((x + cx, y, z + cz), r * 0.93)]
        for k in range(26):
            a, h = k * 2.399, 1 - 2 * (k + 0.5) / 26
            q = math.sqrt(1 - h * h)
            folhas.append(bola((x + cx + math.sin(a) * q * r * 0.86, y + h * r * 0.86, z + cz + math.cos(a) * q * r * 0.86), r * 0.25, sub=2))
        peca(N, "verde" if v < 3 else "folha", massa(folhas, 0.03, 1, 480))
    peca(N, "vermelho", torno([(0, 0), (0.22, 0), (0.25, 0.04), (0.31, 0.38), (0.35, 0.39), (0.35, 0.48), (0.29, 0.48), (0.27, 0.42), (0, 0.42)], (x, 0, z), passos=3))
    peca(N, "fundo", torno([(0, 0), (0.28, 0), (0.28, 0.02), (0, 0.03)], (x, 0.42, z)))

# Mesa de cada um: a cor do dono entra como "roupa".
N = "mesa"
peca(N, "madeira", caixa((0, 0.78, 0), (2.1, 0.13, 0.96), 0.055, seg=5))
peca(N, "claro", *[caixa((l * 0.9, 0.37, 0), (0.13, 0.72, 0.82), 0.05, seg=4) for l in LADOS])
peca(N, "roupa", caixa((0, 0.47, 0.34), (1.68, 0.46, 0.08), 0.03))
peca(N, "claro", caixa((0.58, 0.5, -0.05), (0.52, 0.44, 0.66), 0.04))
peca(N, "metal", caixa((0, 0.862, -0.1), (0.64, 0.035, 0.44), 0.016), caixa((0, 1.075, 0.17), (0.64, 0.44, 0.035), 0.016, (0.22, 0, 0)))
peca(N, "escuro", *[caixa((-0.235 + 0.094 * i, 0.883, -0.2 + 0.075 * j), (0.074, 0.012, 0.056), 0.004, seg=1) for i in range(6) for j in range(3)])
peca(N, "tela_acesa", caixa((0, 1.078, 0.148), (0.57, 0.36, 0.008), 0.003, (0.22, 0, 0)))
peca(N, "luz", bola((0, 1.08, 0.195), (0.065, 0.065, 0.014), (0.22, 0, 0), 3))
peca(N, "roupa", torno([(0, 0), (0.07, 0), (0.078, 0.02), (0.085, 0.15), (0.075, 0.16), (0.068, 0.04), (0, 0.035)], (0.72, 0.845, 0.12), passos=3), argola((0.82, 0.92, 0.12), 0.042, 0.013, giro=(math.pi / 2, 0, 0), voltas=20, secao=8))
peca(N, "fundo", torno([(0, 0), (0.073, 0), (0, 0.005)], (0.72, 0.965, 0.12), voltas=24))
peca(N, "branco", *[caixa((-0.7 + 0.01 * i, 0.855 + 0.014 * i, 0.05), (0.32, 0.013, 0.42), 0.004, (0, 0.2 + 0.05 * i, 0), 1) for i in range(4)])
peca(N, "amarelo", tubo([(-0.62, 0.916, -0.08), (-0.72, 0.916, 0.16)], 0.011, 2, 8))
# Cadeira.
peca(N, "cadeira", caixa((0, 0.33, -0.85), (0.66, 0.13, 0.6), 0.06, seg=5), massa([caixa((0, 0.80, -1.18), (0.62, 0.62, 0.12), 0.055, (-0.1, 0, 0), 4)], 0.02, 4, 700))
peca(N, "metal", tubo([(0, 0.35, -1.08), (0, 0.5, -1.2), (0, 0.7, -1.23)], 0.035), torno([(0, 0), (0.05, 0), (0.05, 0.2), (0, 0.2)], (0, 0.09, -0.85), passos=2),
     *[tubo([(0, 0.1, -0.85), (math.sin(a) * 0.3, 0.07, -0.85 + math.cos(a) * 0.3)], 0.028, 3, 8) for a in (2 * math.pi * i / 5 for i in range(5))])
peca(N, "escuro", *[bola((math.sin(a) * 0.3, 0.04, -0.85 + math.cos(a) * 0.3), 0.04, sub=2) for a in (2 * math.pi * i / 5 for i in range(5))])

# O que muda conforme o tipo de sala (z = 0 é a borda da frente).
TEMAS = {
    0: [("cavalete", -6.7, -2.0, 0.45, 1.1), ("caixas", 1.75, -1.8, -0.3, 1.0)],
    1: [("megafone", -6.7, -2.0, 0.45, 1.1), ("camera", 1.75, -1.8, -0.3, 1.05), ("cavalete", 3.7, -1.5, -0.35, 1.0)],
    2: [("celular", -6.7, -2.0, 0.45, 1.1), ("fliperama", 1.75, -1.8, -0.3, 1.05)],
    3: [("caixas", -6.7, -2.0, 0.45, 1.05), ("carrinho", 1.75, -1.8, -0.3, 1.05)],
    4: [],
}
moldes = {}
for o in [o for o in FEITAS if o.name.split("|")[0] in {t[0] for l in TEMAS.values() for t in l}]:
    moldes.setdefault(o.name.split("|")[0], []).append(o)
    FEITAS.remove(o)
for t, itens in TEMAS.items():
    for nome, x, z, giro, k in itens:
        for o in moldes[nome]:
            c = copia(o)
            c.data.transform(lugar((x, 0, z), (k, k, k), (0, giro, 0)))
            peca(f"tema_{t}", o.name.split(".")[0].split("|")[1], c)
for o in trazer(f"{PACOTES}/impressora/printer.glb").values():
    pintar(o)
    # O corpo preto vira o roxo escuro das cadeiras.
    for d in o.data.color_attributes["Cor"].data:
        if max(d.color[:3]) < 0.45:
            d.color = (0.27, 0.23, 0.40, 1)
    o.data.transform(lugar((3.6, 0.62, -1.3), (2.4, 2.4, 2.4), (0, -0.3, 0)))
    peca("tema_0", "#", o)
peca("tema_0", "claro", caixa((3.6, 0.31, -1.3), (0.9, 0.6, 0.7), 0.05, (0, -0.3, 0)))
movel("trashcan", "tema_0", {"metal": "turquesa", "metalDark": "cadeira"}, (-5.5, 0, -0.8), k=1.75, largo=1.6)
bits("crate_tomatoes", "tema_3", (3.75, 0, -1.4), -0.3, 0.52)
bits("crate_carrots", "tema_3", (-5.35, 0, -1.0), 0.3, 0.5)
bits("table_round_A_decorated", "tema_4", (2.6, 0, -1.9), 0.2, 0.62)
bits("crate_buns", "tema_4", (-6.9, 0, -2.3), 0.4, 0.6)
bits("crate_tomatoes", "tema_4", (-5.7, 0, -1.4), 0.1, 0.55)
bits("oven", "tema_4", (-7.2, 0, -3.6), 0.5, 0.75)

# ---------------------------------------------------------------- o que se mexe de verdade

# Geladeira aberta por dentro. Origem no chão, encostada atrás; portas com dobradiça na origem.
N = "geladeira"
G = 1.56
peca(N, "turquesa", caixa((0, 1.18, 0.05), (G, 2.12, 0.1), 0.04), *[caixa((l * (G / 2 - 0.05), 1.18, 0.5), (0.1, 2.12, 1.0), 0.045, seg=4) for l in LADOS],
     caixa((0, 2.2, 0.5), (G, 0.12, 1.0), 0.05, seg=4), caixa((0, 0.17, 0.5), (G, 0.14, 1.0), 0.05, seg=4))
peca(N, "escuro", *[caixa((l * 0.62, 0.05, z), (0.16, 0.1, 0.16), 0.03) for l in LADOS for z in (0.15, 0.85)])
peca(N, "gelo", caixa((0, 1.18, 0.115), (G - 0.2, 1.9, 0.03), 0.01), *[caixa((l * (G / 2 - 0.115), 1.18, 0.5), (0.03, 1.9, 0.86), 0.01) for l in LADOS])
peca(N, "branco", *[caixa((0, y, 0.5), (G - 0.22, 0.045, 0.8), 0.015) for y in (0.72, 1.2, 1.68)])
for nome, x, y, k in (("food_ingredient_tomato", -0.45, 1.225, 0.5), ("food_ingredient_lettuce", 0.02, 1.225, 0.5), ("food_ingredient_cheese", 0.45, 1.225, 0.5),
                      ("jar_A_medium", -0.45, 0.745, 0.42), ("ketchup", -0.08, 0.745, 0.5), ("mustard", 0.18, 0.745, 0.5), ("food_ingredient_ham", 0.4, 0.745, 0.32),
                      ("food_stew", 0.4, 1.705, 0.4), ("pot_B", -0.35, 0.245, 0.42), ("food_ingredient_carrot", 0.35, 0.245, 0.6)):
    bits(nome, N, (x, y, 0.55), 0.3, k)
for i, c in enumerate(("vermelho", "azul", "amarelo", "verde")):
    peca(N, c, torno([(0, 0), (0.06, 0), (0.068, 0.02), (0.068, 0.17), (0.055, 0.2), (0, 0.2)], (-0.5 + 0.17 * i, 1.705, 0.6), voltas=20, passos=2))
N = "geladeira_porta"
peca(N, "turquesa", caixa((0.385, 1.18, 0.05), (0.76, 2.02, 0.1), 0.045, seg=4))
peca(N, "gelo", caixa((0.385, 1.18, -0.012), (0.62, 1.86, 0.04), 0.015))
peca(N, "metal", tubo([(0.66, 0.95, 0.09), (0.66, 0.95, 0.16), (0.66, 1.45, 0.16), (0.66, 1.45, 0.09)], 0.022, 3, 10))
peca(N, "branco", *[caixa((0.385, y, -0.09), (0.56, 0.1, 0.13), 0.02) for y in (0.55, 1.05, 1.55)])

# Pebolim: comprido no z, com um jogador de cada lado do x.
N = "pebolim"
peca(N, "madeira", *[caixa((l * 0.53, 0.86, 0), (0.09, 0.34, 2.02), 0.035, seg=4) for l in LADOS], *[caixa((0, 0.86, l * 0.98), (1.1, 0.34, 0.09), 0.035, seg=4) for l in LADOS])
peca(N, "campo", caixa((0, 0.755, 0), (0.98, 0.06, 1.88), 0.005))
peca(N, "branco", caixa((0, 0.787, 0), (0.96, 0.006, 0.018), 0.001), argola((0, 0.787, 0), 0.17, 0.007, voltas=40, secao=6),
     *[p for l in LADOS for p in (caixa((0, 0.787, l * 0.7), (0.52, 0.006, 0.016), 0.001), *[caixa((k * 0.26, 0.787, l * 0.81), (0.016, 0.006, 0.23), 0.001) for k in LADOS])])
peca(N, "escuro", *[caixa((0, 0.85, l * 0.93), (0.34, 0.15, 0.03), 0.01) for l in LADOS])
peca(N, "claro", *[caixa((x * 0.46, 0.35, z * 0.86), (0.12, 0.72, 0.12), 0.04, seg=4) for x in LADOS for z in LADOS], *[caixa((x * 0.46, 0.2, 0), (0.07, 0.07, 1.7), 0.03) for x in LADOS])
peca(N, "metal", *[caixa((0.3 * l, 1.045, 0.985 * l), (0.3, 0.02, 0.03), 0.008) for l in LADOS])
for i in range(5):
    peca(N, "vermelho" if i < 3 else "azul", bola((-0.4 + 0.055 * i, 1.07, 0.98), 0.022, sub=2))
for quantos in (1, 2, 3, 5):
    N = f"haste_{quantos}"
    peca(N, "metal", tubo([(-0.92, 0, 0), (0.72, 0, 0)], 0.016, 2, 10))
    peca(N, "escuro", tubo([(-1.06, 0, 0), (-0.88, 0, 0)], 0.036, 2, 12))
    for i in range(quantos):
        x = (i - (quantos - 1) / 2) * {1: 0, 2: 0.36, 3: 0.27, 5: 0.17}[quantos]
        peca(N, "roupa", caixa((x, 0.0, 0), (0.085, 0.13, 0.06), 0.025, seg=3), caixa((x, -0.1, 0), (0.05, 0.1, 0.04), 0.015))
        peca(N, "claro", caixa((x, -0.155, 0.008), (0.062, 0.03, 0.075), 0.012))
        peca(N, "rosto", bola((x, 0.1, 0), 0.045, sub=3))

# Primeiros socorros: origem no meio, atrás. A tampa abre para a esquerda.
N = "socorros"
peca(N, "claro", caixa((0, 0, 0.03), (0.86, 0.7, 0.06), 0.03), *[caixa((l * 0.405, 0, 0.13), (0.05, 0.7, 0.26), 0.02) for l in LADOS], *[caixa((0, l * 0.325, 0.13), (0.86, 0.05, 0.26), 0.02) for l in LADOS], caixa((0, 0.0, 0.12), (0.8, 0.03, 0.2), 0.01))
peca(N, "vermelho", torno([(0, 0), (0.07, 0), (0.07, 0.16), (0.05, 0.18), (0, 0.18)], (-0.25, -0.3, 0.13), voltas=20, passos=2), caixa((0.2, 0.1, 0.13), (0.24, 0.16, 0.1), 0.02))
peca(N, "azul", torno([(0, 0), (0.055, 0), (0.055, 0.13), (0, 0.15)], (-0.08, -0.3, 0.13), voltas=20, passos=2))
peca(N, "branco", torno([(0, 0), (0.09, 0), (0.09, 0.1), (0, 0.1)], (0.18, -0.3, 0.14), voltas=24, passos=2), caixa((0.2, 0.1, 0.185), (0.05, 0.12, 0.01), 0.002), caixa((0.2, 0.1, 0.186), (0.12, 0.05, 0.01), 0.002))
peca(N, "verde", torno([(0, 0), (0.05, 0), (0.05, 0.2), (0.03, 0.24), (0, 0.24)], (-0.2, 0.02, 0.13), voltas=20, passos=2))
N = "socorros_tampa"
peca(N, "branco", caixa((0.43, 0, 0.03), (0.86, 0.7, 0.06), 0.028, seg=4))
peca(N, "vermelho", caixa((0.43, 0, 0.065), (0.14, 0.44, 0.02), 0.01), caixa((0.43, 0, 0.065), (0.44, 0.14, 0.02), 0.01))
peca(N, "metal", caixa((0.8, 0, 0.075), (0.04, 0.14, 0.04), 0.015))

# Mesa do debate: o tampo de vidro é posto pela janela, que sabe desenhar transparência.
N = "mesa_vidro"
peca(N, "branco", *[tubo([(x * 1.02, 0.02, z * 0.5), (x * 0.9, 0.42, z * 0.42), (x * 1.0, 0.8, z * 0.48)], 0.045, 6, 14) for x in LADOS for z in LADOS],
     caixa((0, 0.42, 0), (1.74, 0.05, 0.1), 0.02), *[caixa((x * 0.9, 0.42, 0), (0.08, 0.05, 0.86), 0.02) for x in LADOS])
peca(N, "azul", torno([(0, 0), (0.05, 0), (0.055, 0.14), (0.045, 0.14), (0, 0.02)], (-0.78, 0.88, 0.25), voltas=20, passos=2))
peca(N, "vermelho", torno([(0, 0), (0.05, 0), (0.055, 0.14), (0.045, 0.14), (0, 0.02)], (0.78, 0.88, 0.25), voltas=20, passos=2))
peca(N, "metal", *[tubo([(x * 0.55, 0.87, 0.1), (x * 0.55, 1.0, 0.1), (x * 0.66, 1.1, 0.1)], 0.013, 4, 8) for x in LADOS])
peca(N, "escuro", *[bola((x * 0.68, 1.12, 0.1), (0.05, 0.035, 0.035), (0, 0, x * 0.7), 2) for x in LADOS])
peca(N, "madeira", torno([(0, 0), (0.12, 0), (0.12, 0.03), (0, 0.03)], (0, 0.88, -0.28), voltas=24, passos=2), caixa((0.02, 0.96, -0.28), (0.16, 0.08, 0.08), 0.02), tubo([(0.02, 0.96, -0.28), (0.02, 0.93, -0.02)], 0.014, 2, 8))
for x in LADOS:
    peca(N, "claro", torno([(0, 0), (0.22, 0), (0.2, 0.04), (0.06, 0.08), (0.06, 0.26), (0.24, 0.3), (0, 0.3)], (x * 1.62, 0.02, 0), passos=3))
    peca(N, "azul" if x < 0 else "vermelho", torno([(0, 0), (0.28, 0), (0.32, 0.05), (0.31, 0.1), (0.24, 0.13), (0, 0.125)], (x * 1.62, 0.31, 0)))

# O que vai na mão, com a origem na palma.
def na_mao(nome, arquivo, k):
    for o in trazer(f"{BITS}/{arquivo}.gltf").values():
        pintar(o)
        co = [v.co for v in o.data.vertices]
        meio = [(min(v[e] for v in co) + max(v[e] for v in co)) / 2 for e in range(3)]
        o.data.transform(Matrix.Scale(k, 4) @ Matrix.Translation([-m for m in meio]))
        peca(nome, "#", o)


na_mao("mao_sanduiche", "food_burger", 0.42)
na_mao("mao_tomate", "food_ingredient_tomato", 0.5)
na_mao("mao_cenoura", "food_ingredient_carrot", 0.62)
na_mao("mao_queijo", "food_ingredient_cheese_slice", 0.55)
na_mao("mao_panela", "pan_A", 0.42)
N = "mao_rosquinha"
peca(N, "papelao", argola((0, 0, 0), 0.085, 0.05, (1, 0.9, 1)))
peca(N, "rosa", argola((0, 0.014, 0), 0.085, 0.048, (1, 0.9, 1)))
for i, c in enumerate(("amarelo", "azul", "branco", "verde", "vermelho", "amarelo", "azul", "branco")):
    a = i * 0.79
    peca(N, c, caixa((math.sin(a) * 0.085, 0.06, math.cos(a) * 0.085), (0.032, 0.01, 0.01), 0.004, (0, a * 3, 0), 2))
N = "mao_suco"
peca(N, "laranja", torno([(0, 0), (0.058, 0), (0.07, 0.19), (0, 0.19)], (0, -0.1, 0), voltas=24, passos=2))
peca(N, "branco", torno([(0.07, 0), (0.075, 0.0), (0.075, 0.03), (0, 0.035)], (0, 0.09, 0), voltas=24, passos=2), tubo([(0.01, 0.1, 0), (0.02, 0.22, 0), (0.05, 0.27, 0.0)], 0.011, 4, 8))
N = "mao_lata"
peca(N, "vermelho", torno([(0, 0), (0.05, 0), (0.062, 0.02), (0.062, 0.17), (0.05, 0.195), (0, 0.195)], (0, -0.1, 0), voltas=24, passos=2))
peca(N, "metal", torno([(0, 0), (0.05, 0), (0.05, 0.008), (0, 0.004)], (0, 0.095, 0), voltas=24, passos=2))
peca(N, "branco", torno([(0.063, 0), (0.065, 0.005), (0.065, 0.045), (0.063, 0.05)], (0, -0.03, 0), voltas=24, passos=2))
N = "mao_caneca"
peca(N, "branco", torno([(0, 0), (0.06, 0), (0.068, 0.02), (0.07, 0.14), (0.06, 0.14), (0.055, 0.03), (0, 0.025)], (0, -0.07, 0), voltas=24, passos=2), argola((0.085, 0, 0), 0.04, 0.012, giro=(math.pi / 2, 0, 0), voltas=20, secao=8))
peca(N, "fundo", torno([(0, 0), (0.06, 0), (0, 0.004)], (0, 0.055, 0), voltas=20, passos=2))
N = "mao_livro"
peca(N, "vermelho", *[caixa((l * 0.115, 0, -0.012), (0.23, 0.32, 0.016), 0.006, (0, -l * 0.28, 0)) for l in LADOS])
peca(N, "branco", *[caixa((l * 0.11, 0, 0.012), (0.2, 0.29, 0.026), 0.006, (0, -l * 0.28, 0)) for l in LADOS])
N = "mao_regador"
peca(N, "azul", torno([(0, 0), (0.11, 0), (0.12, 0.03), (0.1, 0.19), (0.09, 0.19), (0, 0.18)], (0, -0.14, 0), voltas=28, passos=3), tubo([(0, -0.09, 0.09), (0, 0.0, 0.2), (0, 0.07, 0.27)], 0.022, 5, 10), argola((0, 0.06, -0.06), 0.09, 0.014, giro=(0, 0, math.pi / 2), voltas=24, secao=8))
peca(N, "claro", bola((0, 0.08, 0.28), (0.04, 0.03, 0.03), sub=3))
N = "mao_colher"
peca(N, "madeira", tubo([(0, -0.2, 0.02), (0, 0.12, 0)], 0.014, 3, 8), bola((0, -0.22, 0.02), (0.04, 0.05, 0.02), sub=3))
N = "mao_celular"
peca(N, "escuro", caixa((0, 0, 0), (0.12, 0.21, 0.02), 0.009))
peca(N, "tela", caixa((0, 0, 0.011), (0.1, 0.18, 0.004), 0.001))

# ---------------------------------------------------------------- decoração: trinta escolhas (origem no chão, de frente para +z)
MADEIRA = {"wood": "madeira", "woodDark": "fundo", "metal": "metal", "metalMedium": "cadeira", "metalDark": "escuro", "metalLight": "claro", "carpet": "sofa", "carpetBlue": "sofa",
           "carpetDarker": "sofa_escuro", "carpetWhite": "branco", "plant": "verde", "lamp": "abajur", "glass": "vidro", "_defaultMat": "claro", "fur": "marrom"}


def decorar(destino, nome, k=2.2, c=(0, 0, 0), giro=0.0, **outras):
    """Um modelo do Kenney inteiro, com as partes que ele tem soltas (portas, colcha, caneca) no lugar certo."""
    partes = list(trazer(f"{KENNEY}/{nome}.glb").values())
    co = [v.co for o in partes for v in o.data.vertices]
    meio = [(min(v[e] for v in co) + max(v[e] for v in co)) / 2 for e in (0, 2)]
    baixo = min(v[1] for v in co)
    tintas = {**MADEIRA, **outras}
    for o in partes:
        o.data.transform(lugar(c, (k, k, k), (0, giro, 0)) @ Matrix.Translation((-meio[0], -baixo, -meio[1])))
        for i, m in enumerate(o.data.materials):
            q = filtrar(o, lambda f: f.material_index == i)
            if not len(q.data.polygons):
                continue
            bm = bmesh.new()
            bm.from_mesh(q.data)
            bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0008)
            bm.to_mesh(q.data)
            bm.free()
            for p in q.data.polygons:
                p.use_smooth = True
            q = modificar(q, ("BEVEL", dict(width=0.018, segments=2, limit_method="ANGLE", angle_limit=0.35, harden_normals=True)))
            peca(destino, tintas[m.name.split(".")[0]], q)


# Sofás do canto de descanso: encostados atrás, de frente para +z.
N = "m_sofa_classico"
peca(N, "sofa", caixa((0, 0.27, 0.05), (2.9, 0.42, 1.05), 0.14, seg=5), *[caixa((l * 0.6, 0.53, 0.15), (1.17, 0.2, 0.9), 0.095, seg=6) for l in LADOS])
peca(N, "sofa_escuro", caixa((0, 0.58, -0.45), (2.95, 1.0, 0.44), 0.18, seg=6), *[caixa((l * 1.44, 0.42, 0.05), (0.38, 0.74, 1.08), 0.16, seg=6) for l in LADOS])
for l, c in ((-1, "amarelo"), (1, "azul")):
    peca(N, c, massa([caixa((l * 0.98, 0.82, -0.15), (0.5, 0.5, 0.2), 0.095, (-0.25, 0, 0), 5)], 0.02, 6, 500))
peca(N, "escuro", *[bola((l * 1.4, 0.05, 0.45 - 0.8 * i), 0.06, sub=2) for i in range(2) for l in LADOS])
decorar("m_sofa_lounge", "loungeSofa", 2.5)
decorar("m_sofa_design", "loungeDesignSofa", 2.4)
decorar("m_sofa_canto", "loungeSofaLong", 2.3)
decorar("m_poltrona", "loungeChair", 2.2)
decorar("m_poltrona_relax", "loungeChairRelax", 1.9)
decorar("m_poltrona_design", "loungeDesignChair", 1.7)
decorar("m_banquinho", "loungeSofaOttoman", 1.9)
decorar("m_cama", "bedSingle", 2.0)
decorar("m_tv_moderna", "cabinetTelevision", 2.3)
decorar("m_tv_moderna", "televisionModern", 2.2, (0, 0.71, 0), metal="tela")
decorar("m_tv_antiga", "cabinetTelevisionDoors", 1.9)
decorar("m_tv_antiga", "televisionVintage", 2.6, (0, 0.59, 0), metal="tela")
decorar("m_estante_alta", "bookcaseOpen", 2.2)
decorar("m_estante_larga", "bookcaseClosedWide", 2.1)
for y in (0.07, 0.63, 1.17):
    for x in (-0.55, -0.1, 0.45):
        decorar("m_estante_larga", "books", 2.0, (x, y, 0.02), 0.0, carpetDarker="vermelho", metal="amarelo")
for y in (0.08, 0.68, 1.26):
    decorar("m_estante_alta", "books", 2.2, (0, y, 0.02), 0.0, carpetDarker="roxo", metal="turquesa")
decorar("m_armarinho", "bookcaseClosedDoors", 2.5)
decorar("m_abajur_redondo", "lampRoundFloor", 2.35)
decorar("m_abajur_quadrado", "lampSquareFloor", 2.35)
decorar("m_planta_grande", "pottedPlant", 2.3)
decorar("m_planta_mesa", "sideTable", 1.35)
decorar("m_planta_mesa", "plantSmall1", 2.0, (0, 0.5, 0))
decorar("m_cacto", "plantSmall3", 4.6)
decorar("m_caixa_de_som", "speaker", 2.3)
decorar("m_radio", "sideTableDrawers", 1.45)
decorar("m_radio", "radio", 1.8, (0, 0.55, 0), wood="vermelho")
N = "m_urso"
peca(N, "marrom", massa([bola((0, 0.36, 0), (0.3, 0.34, 0.26)), bola((0, 0.86, 0.02), (0.27, 0.25, 0.24)), *[bola((l * 0.21, 1.07, 0), 0.1) for l in LADOS],
                          *[bola((l * 0.31, 0.5, 0.12), (0.11, 0.19, 0.11), (0.5, 0, l * 0.5)) for l in LADOS], *[bola((l * 0.2, 0.13, 0.3), (0.13, 0.12, 0.2)) for l in LADOS]], 0.02, 4, 2400))
peca(N, "papelao", bola((0, 0.8, 0.21), (0.13, 0.1, 0.09)), bola((0, 0.38, 0.17), (0.19, 0.22, 0.11)), *[bola((l * 0.2, 0.13, 0.46), (0.09, 0.08, 0.05)) for l in LADOS])
peca(N, "escuro", bola((0, 0.84, 0.29), (0.045, 0.035, 0.03), sub=3), *[bola((l * 0.1, 0.93, 0.225), 0.03, sub=3) for l in LADOS])
peca(N, "vermelho", *[bola((l * 0.09, 0.63, 0.24), (0.09, 0.06, 0.04), (0, 0, l * 0.3), 3) for l in LADOS], bola((0, 0.63, 0.26), 0.035, sub=2))
decorar("m_cabideiro", "coatRackStanding", 2.4)
decorar("m_cafe", "kitchenCabinet", 1.75)
decorar("m_cafe", "kitchenCoffeeMachine", 1.8, (0, 0.79, 0), metalMedium="vermelho")
decorar("m_mesa_centro", "tableCoffee", 1.7)
decorar("m_mesa_centro", "books", 1.8, (0.2, 0.39, 0), 0.4, carpetDarker="azul")
decorar("m_lavadora", "washer", 2.0)
decorar("m_tapete_redondo", "rugRound", 3.2, carpet="tapete", carpetDarker="tapete_borda")
decorar("m_tapete_retangular", "rugRectangle", 2.4, carpet="tapete", carpetDarker="tapete_borda")
decorar("m_tapete_quadrado", "rugSquare", 3.0, carpet="tapete2", carpetDarker="tapete2_borda")
decorar("m_tapete_macio", "rugRounded", 2.4, carpet="tapete2", carpetDarker="tapete2_borda")

# O provador: estantes com nichos e um palco redondo.
def vitrine(nome, colunas, cw, linhas=4, ch=0.84):
    larg, alt = colunas * cw, linhas * ch
    for i in range(colunas):
        peca(nome, "painel" if i % 2 else "madeira", caixa(((i + 0.5) * cw - larg / 2, alt / 2, -0.34), (cw, alt, 0.06), 0.01))
    peca(nome, "madeira", *[caixa((l * (larg / 2 + 0.05), alt / 2, 0), (0.13, alt + 0.1, 0.78), 0.05, seg=4) for l in LADOS],
         *[caixa((0, j * ch, 0), (larg + 0.1, 0.075, 0.72), 0.03, seg=4) for j in range(1, linhas)])
    peca(nome, "claro", caixa((0, alt + 0.06, 0.02), (larg + 0.36, 0.17, 0.92), 0.07, seg=5), caixa((0, -0.05, 0.02), (larg + 0.3, 0.17, 0.88), 0.06, seg=5))
    peca(nome, "metal", *[tubo([((i + 0.5) * cw - larg / 2, (j + 1) * ch - 0.1, -0.32), ((i + 0.5) * cw - larg / 2, (j + 1) * ch - 0.1, -0.12)], 0.018, 2, 8) for i in range(colunas) for j in range(linhas)])
    peca(nome, "amarelo", bola((0, alt + 0.22, 0.05), (0.13, 0.13, 0.09), sub=3))


vitrine("vitrine_3", 3, 0.98)
vitrine("vitrine_4", 4, 0.80)
peca("palco", "claro", torno([(0, 0), (1.12, 0), (1.18, 0.05), (1.18, 0.15), (1.12, 0.2), (0, 0.2)], (0, -0.2, 0), voltas=96, passos=3))
peca("palco", "amarelo", torno([(1.14, 0), (1.2, 0), (1.215, 0.03), (1.2, 0.06), (1.14, 0.06)], (0, -0.13, 0), voltas=96, passos=2))
peca("palco", "vermelho", torno([(0, 0), (0.98, 0), (1.0, 0.012), (0.98, 0.022), (0, 0.022)], (0, -0.005, 0), voltas=96, passos=2))
# Cortina ao fundo, com pregas.
bm = bmesh.new()
bmesh.ops.create_grid(bm, x_segments=420, y_segments=4, size=0.5)
bm.transform(Matrix(((13.0, 0, 0, 0), (0, 5.4, 0, 2.3), (0, 0, 1, -1.35), (0, 0, 0, 1))))
for v in bm.verts:
    v.co.z += 0.13 * math.sin(v.co.x * 7.5) + 0.04 * math.sin(v.co.x * 17 + 1)
peca("cortina", "tapete2_borda", objeto(bm))
peca("cortina", "tapete2", caixa((0, -0.42, 1.6), (14, 0.4, 8), 0.02))

# ---------------------------------------------------------------- a varanda e o detetive

# Detetive: sobretudo bege de cinto, gravata e chapéu de feltro.
BASE_D = copia(BASE)
N = "roupa_11"
peca(N, "branco", corpo(0.0))
saia = torno([(0.262, 0.06), (0.288, -0.02), (0.318, -0.17), (0.322, -0.185), (0.296, -0.185), (0.262, -0.02), (0.24, 0.06)], s=(1, 1, 0.9), voltas=60)
peca(N, "bege", pedaco(BASE_D, lambda x, y, z: not (z > 0 and abs(x) < (y - 0.27) * 0.5 + 0.002) and y < 0.50, 0.002, 0.034, faces=2400),
     massa([saia], 0.01, 2, 1500, [caixa((0.02, -0.16, 0.3), (0.022, 0.34, 0.2), 0.001)]))
peca(N, "caqui", *[pedaco(BASE_D, lambda x, y, z, l=l: z > 0 and 0.27 < y < 0.49 and 0 < l * x - (y - 0.27) * 0.5 < 0.085 - abs(y - 0.40) * 0.2, 0.03, 0.02, faces=600) for l in LADOS],
     pedaco(BASE_D, lambda x, y, z: 0.105 < y < 0.165, 0.032, 0.018, faces=900),
     massa([mecha([(math.sin(a) * 0.17, 0.51 + 0.02 * math.cos(a), -math.cos(a) * 0.155) for a in (-2.2, -1.5, -0.8, 0, 0.8, 1.5, 2.2)], [0.03, 0.045, 0.05, 0.05, 0.05, 0.045, 0.03])], 0.01, 3, 900))
peca(N, "amarelo", caixa((0, 0.135, 0.298), (0.085, 0.085, 0.02), 0.01))
peca(N, "caqui", caixa((0, 0.135, 0.306), (0.045, 0.045, 0.02), 0.006))
peca(N, "vermelho", pedaco(BASE_D, lambda x, y, z: z > 0 and 0.27 < y < 0.42 and abs(x) < 0.03, 0.004, 0.018, 0.007, 4, 400), bola((0, 0.445, 0.178), (0.034, 0.03, 0.026), sub=3))
peca(N, "escuro", *[bola((l * 0.075, y, z), (0.018, 0.018, 0.011), sub=2) for l in LADOS for y, z in ((0.225, 0.279), (0.05, 0.292))])
peca("braco_11", "bege", torno([(0, -0.09), (0.075, -0.05), (0.094, 0.1), (0.09, 0.5), (0.094, 0.86), (0.07, 0.95), (0, 0.95)], voltas=20))
peca("braco_11", "caqui", torno([(0.085, 0.74), (0.104, 0.75), (0.106, 0.9), (0.088, 0.92)], voltas=20, passos=2))
sola = massa(planta(1.04), 0.009, 3, 700, [caixa((0, -0.13, 0), (1, 0.2, 1), 0.001), caixa((0, 0.12, 0), (1, 0.2, 1), 0.001)])
sola.data.transform(lugar((0, -0.05, 0), (1, 1.35, 1)))
peca("pe_11", "escuro", sola)
peca("pe_11", "marrom", massa([bola((0, 0.0, 0.115), (0.09, 0.066, 0.108)), bola((0, 0.012, -0.04), (0.084, 0.088, 0.092)), bola((0, 0.03, 0.03), (0.082, 0.075, 0.09)),
     argola((0, 0.08, -0.04), 0.062, 0.022)], 0.009, 4, 1100, [caixa((0, -0.15, 0), (1, 0.2, 1), 0.001)]))
N = "chapeu_10"
copa = massa([torno([(0, 0.52), (0.2, 0.53), (0.33, 0.49), (0.40, 0.36), (0.445, 0.19), (0.42, 0.17), (0, 0.17)], (0, 0, -0.03), (1, 1, 0.98))], 0.013, 4, 1700,
     [bola((0, 0.585, -0.03), (0.075, 0.115, 0.32)), *[bola((l * 0.24, 0.55, 0.30), (0.10, 0.12, 0.13)) for l in LADOS]])
aba = bmesh.new()
aneis = [[aba.verts.new((math.sin(a) * r, 0.185 + (r - 0.42) * (0.42 * abs(math.sin(a)) ** 2 - 0.42 * max(0, math.cos(a))), math.cos(a) * r * 0.99 - 0.02)) for a in (2 * math.pi * i / 64 for i in range(64))] for r in (0.40, 0.47, 0.54, 0.60)]
for a, b in zip(aneis, aneis[1:]):
    for i in range(64):
        aba.faces.new((a[i], b[i], b[(i + 1) % 64], a[(i + 1) % 64]))
peca(N, "bege", copa, massa([modificar(objeto(aba), ("SOLIDIFY", dict(thickness=0.032, offset=0)))], 0.01, 3, 1700))
peca(N, "marrom", torno([(0.43, 0.20), (0.455, 0.205), (0.438, 0.285), (0.415, 0.285)], (0, 0, -0.03), (1, 1, 0.98), 48, 2), caixa((0.44, 0.245, -0.03), (0.03, 0.09, 0.12), 0.012))
bpy.data.objects.remove(BASE_D)

N = "mao_lupa"
peca(N, "metal", argola((0, 0.24, 0), 0.125, 0.02, giro=(math.pi / 2, 0, 0), voltas=36, secao=10))
peca(N, "vidro", torno([(0, -0.008), (0.115, -0.006), (0.115, 0.006), (0, 0.008)], (0, 0.24, 0), giro=(math.pi / 2, 0, 0), voltas=32, passos=1))
peca(N, "madeira", tubo([(0, 0.12, 0), (0, -0.02, 0), (0, -0.1, 0)], 0.024, 3, 12))
N = "mao_espeto"
peca(N, "metal", tubo([(0, -0.1, 0), (0, 0.42, 0)], 0.009, 2, 8))
peca(N, "madeira", tubo([(0, -0.14, 0), (0, -0.02, 0)], 0.02, 2, 10))
for i, c in enumerate(("marrom", "vermelho", "marrom", "verde", "marrom")):
    peca(N, c, caixa((0, 0.09 + 0.065 * i, 0), (0.085, 0.056, 0.075), 0.022, (0, i * 0.4, 0), 3))

# Lixeira de pedal: origem no chão; a tampa gira na origem, atrás.
N = "lixeira"
peca(N, "turquesa", torno([(0, 0.07), (0.35, 0.07), (0.38, 0.09), (0.45, 0.88), (0.47, 0.90), (0.47, 0.95), (0.44, 0.95), (0.41, 0.90), (0.35, 0.16), (0, 0.16)], voltas=56, passos=2))
peca(N, "escuro", torno([(0, 0), (0.37, 0), (0.40, 0.03), (0.38, 0.09), (0, 0.09)], voltas=56, passos=2), caixa((0, 0.05, 0.44), (0.2, 0.04, 0.16), 0.018))
peca(N, "fundo", torno([(0, 0), (0.35, 0), (0, 0.004)], (0, 0.165, 0), voltas=40, passos=1))
for i in range(3):
    a0 = i * 2 * math.pi / 3 + 0.35
    arc = lambda a, f=0.0: (math.sin(a) * 0.17, 0.52 + math.cos(a) * 0.17, 0.418 + math.cos(a) * 0.17 * 0.087 - (math.sin(a) * 0.17) ** 2 * 1.2 + f)
    peca(N, "branco", tubo([arc(a0 + k * 0.32) for k in range(5)], 0.026, 4, 10))
    x, y, z = arc(a0 + 1.62)
    peca(N, "branco", torno([(0, 0.11), (0.068, 0), (0, 0)], (x, y, z), (1, 1, 0.45), 20, 1, giro=(0, 0, -(a0 + 1.62) - math.pi / 2)))
N = "lixeira_tampa"
peca(N, "turquesa", torno([(0, 0.12), (0.16, 0.115), (0.36, 0.075), (0.48, 0.015), (0.49, 0), (0.46, 0), (0, 0.06)], (0, 0, 0.45), voltas=56))
peca(N, "claro", tubo([(-0.1, 0.10, 0.45), (-0.08, 0.17, 0.45), (0.08, 0.17, 0.45), (0.1, 0.10, 0.45)], 0.022, 4, 10))
N = "bolinha_de_papel"
peca(N, "branco", massa([bola((math.sin(i * 2.4) * 0.05, math.cos(i * 1.7) * 0.05, math.sin(i * 1.1) * 0.05), 0.062, sub=2) for i in range(9)], 0.013, 0, 260))

# Mesa do detetive, de frente para +z: abajur, pasta, papéis e a lupa entalhada.
N = "mesa_detetive"
peca(N, "marrom", caixa((0, 0.76, 0), (1.8, 0.11, 0.86), 0.04, seg=4), *[caixa((l * 0.66, 0.36, 0), (0.4, 0.72, 0.74), 0.035) for l in LADOS])
peca(N, "fundo", caixa((0, 0.42, 0.3), (0.96, 0.56, 0.06), 0.02), *[caixa((l * 0.66, 0.37, 0.375), (0.3, 0.52, 0.02), 0.01) for l in LADOS])
peca(N, "amarelo", argola((-0.05, 0.49, 0.345), 0.12, 0.024, giro=(math.pi / 2, 0, 0), voltas=36, secao=10), tubo([(0.04, 0.40, 0.345), (0.16, 0.27, 0.345)], 0.028, 3, 10),
     *[bola((l * 0.66, 0.40, 0.392), (0.03, 0.03, 0.018), sub=2) for l in LADOS])
peca(N, "amarelo", torno([(0, 0), (0.12, 0), (0.12, 0.02), (0.02, 0.05), (0.016, 0.28), (0, 0.28)], (-0.66, 0.815, 0.02), voltas=24, passos=2))
peca(N, "verde", tubo([(-0.82, 1.1, 0.06), (-0.5, 1.1, 0.06)], 0.075, 3, 18))
peca(N, "abajur", tubo([(-0.8, 1.05, 0.075), (-0.52, 1.05, 0.075)], 0.052, 2, 12))
peca(N, "papelao", caixa((0.52, 0.828, 0.02), (0.5, 0.025, 0.36), 0.008, (0, -0.15, 0)), caixa((0.4, 0.835, 0.2), (0.16, 0.025, 0.07), 0.008, (0, -0.15, 0)))
peca(N, "branco", caixa((0.53, 0.846, 0.01), (0.42, 0.014, 0.3), 0.004, (0, -0.1, 0)), caixa((-0.02, 0.822, 0.08), (0.34, 0.012, 0.44), 0.004, (0, 0.2, 0)))
peca(N, "metal", *[caixa((-0.02 + k * 0.012, 0.831, 0.08 + k * 0.06), (0.22, 0.004, 0.016), 0.001, (0, 0.2, 0)) for k in range(-2, 3)])
peca(N, "vermelho", caixa((0.53, 0.858, 0.01), (0.2, 0.006, 0.07), 0.001, (0, 0.25, 0)))

# Varanda: z = 0 é a borda da frente. O piso é de deque, no nível da sala.
FIM, COMPRIDA = 18.3, 9.2
N = "varanda"
lv, cv = FIM - DIREITA - 0.3, (FIM + DIREITA + 0.3) / 2
peca(N, "base", caixa((cv + 0.15, -0.38, -COMPRIDA / 2), (lv + 0.55, 0.58, COMPRIDA + 0.9), 0.2, seg=5))
for tom in range(3):
    peca(N, ("madeira", "painel", "deque")[tom], *[caixa((cv + 0.03, -0.045, -(k + 0.5) * COMPRIDA / 28), (lv + 0.06, 0.09, COMPRIDA / 28 - 0.025), 0.012, seg=2) for k in range(28) if (k * 7) % 3 == tom])
grade = [caixa((FIM - 0.07, 0.42, -z), (0.13, 0.94, 0.13), 0.035) for z in (0.1, 2.4, 4.7, 7.0, 9.1)] + [caixa((x, 0.42, -9.13), (0.13, 0.94, 0.13), 0.035) for x in (13.92, 16.0)]
peca(N, "claro", *grade, caixa((FIM - 0.07, 0.92, -COMPRIDA / 2), (0.2, 0.09, COMPRIDA + 0.06), 0.035), caixa(((13.85 + FIM) / 2, 0.92, -9.13), (FIM - 13.85, 0.09, 0.2), 0.035),
     *[caixa((FIM - 0.07, y, -COMPRIDA / 2), (0.05, 0.07, COMPRIDA), 0.015) for y in (0.3, 0.58)], *[caixa(((13.85 + FIM) / 2, y, -9.13), (FIM - 13.85, 0.07, 0.05), 0.015) for y in (0.3, 0.58)])
# Mourões da rede, e o varal de luzes entre eles e a parede.
RX, RZ, RY = 17.15, (-8.15, -4.45), 1.42
peca(N, "marrom", *[torno([(0, 0), (0.1, 0), (0.085, 0.1), (0.075, 1.75), (0.09, 1.8), (0.05, 1.86), (0, 1.86)], (RX, 0, z), voltas=24, passos=2) for z in RZ], *[torno([(0, 0), (0.06, 0), (0.05, 2.3), (0, 2.32)], (14.05, 0, z), voltas=20, passos=2) for z in (-8.8, -5.2)])
fios = (((14.05, 2.26, -8.8), (RX, 1.8, RZ[0])), ((14.05, 2.26, -5.2), (RX, 1.8, RZ[1])), ((14.05, 2.26, -8.8), (14.05, 2.26, -5.2)))
for f, (a, b) in enumerate(fios):
    a, b = Vector(a), Vector(b)
    em = lambda t: a.lerp(b, t) - Vector((0, 0.34 * 4 * t * (1 - t), 0))
    peca(N, "escuro", tubo([tuple(em(k / 8)) for k in range(9)], 0.011, 2, 6))
    peca(N, "abajur", *[bola(tuple(em((k + 0.5) / 7) - Vector((0, 0.055, 0))), (0.045, 0.058, 0.045), sub=2) for k in range(7)])
# Mesinha de barril com dois bancos, e o vaso no canto.
peca(N, "madeira", torno([(0, 0), (0.27, 0), (0.34, 0.33), (0.29, 0.66), (0, 0.66)], (15.2, 0, -6.05), voltas=40), torno([(0, 0), (0.42, 0), (0.44, 0.03), (0.42, 0.06), (0, 0.06)], (15.2, 0.66, -6.05), voltas=48, passos=2))
peca(N, "escuro", *[torno([(r, 0), (r + 0.012, 0.01), (r + 0.012, 0.06), (r, 0.07)], (15.2, y, -6.05), voltas=40, passos=1) for y, r in ((0.12, 0.302), (0.47, 0.322))])
for x, c in ((14.42, "vermelho"), (15.98, "azul")):
    peca(N, "claro", torno([(0, 0), (0.22, 0), (0.2, 0.04), (0.1, 0.1), (0.1, 0.2), (0.24, 0.28), (0, 0.28)], (x, 0.01, -6.05)))
    peca(N, c, torno([(0, 0), (0.28, 0), (0.32, 0.05), (0.31, 0.1), (0.24, 0.13), (0, 0.125)], (x, 0.28, -6.05)))
peca(N, "laranja", torno([(0, 0), (0.052, 0), (0.064, 0.17), (0, 0.17)], (15.08, 0.72, -5.95), voltas=20, passos=2))
peca(N, "branco", tubo([(15.09, 0.86, -5.95), (15.13, 1.0, -5.95)], 0.01, 2, 8), torno([(0, 0), (0.13, 0), (0.16, 0.03), (0, 0.02)], (15.34, 0.72, -6.12), voltas=28, passos=2))
peca(N, "marrom", *[bola((15.34 + math.sin(k * 2.1) * 0.06, 0.765, -6.12 + math.cos(k * 2.1) * 0.06), (0.045, 0.03, 0.035), sub=2) for k in range(4)])
folhas = [bola((17.75, 0.72, -8.72), 0.26)] + [bola((17.75 + math.sin(k * 2.4) * math.sqrt(1 - (1 - 2 * (k + 0.5) / 22) ** 2) * 0.24, 0.72 + (1 - 2 * (k + 0.5) / 22) * 0.24, -8.72 + math.cos(k * 2.4) * math.sqrt(1 - (1 - 2 * (k + 0.5) / 22) ** 2) * 0.24), 0.09, sub=2) for k in range(22)]
peca(N, "folha", massa(folhas, 0.022, 1, 700))
peca(N, "vermelho", torno([(0, 0), (0.17, 0), (0.24, 0.32), (0.27, 0.33), (0.27, 0.4), (0.22, 0.4), (0.2, 0.36), (0, 0.36)], (17.75, 0, -8.72), passos=3))

# A rede balança em volta da origem, que fica na altura dos ganchos, no meio.
N = "rede"
meia = (RZ[1] - RZ[0]) / 2
pano = {k: bmesh.new() for k in ("vermelho", "claro", "azul")}
def na_rede(u, v):
    """u de -1 a 1 ao comprido, v de -1 a 1 na largura."""
    larga = 0.52 * (1 - abs(u) ** 3 * 0.62)
    fundo_ = -0.98 + 0.62 * abs(u) ** 2.2
    return (v * larga, fundo_ + 0.24 * v * v * (1 - 0.5 * abs(u)), u * 1.42)
listras = ("vermelho", "claro", "vermelho", "azul", "claro", "azul", "vermelho", "claro", "vermelho")
for i, c in enumerate(listras):
    bm = pano[c]
    v0, v1 = -1 + 2 * i / 9, -1 + 2 * (i + 1) / 9
    linhas = [[bm.verts.new(na_rede(-1 + 2 * k / 40, v0 + (v1 - v0) * j / 3)) for j in range(4)] for k in range(41)]
    for a, b in zip(linhas, linhas[1:]):
        for j in range(3):
            bm.faces.new((a[j], b[j], b[j + 1], a[j + 1]))
for c, bm in pano.items():
    bm.normal_update()
    peca(N, c, modificar(objeto(bm), ("SOLIDIFY", dict(thickness=0.02, offset=0))))
peca(N, "claro", *[tubo([na_rede(l, v), (v * 0.05, -0.12, l * (meia - 0.22)), (0, 0, l * (meia - 0.05))], 0.009, 4, 6) for l in LADOS for v in (-1, -0.6, -0.2, 0.2, 0.6, 1)],
     *[massa([mecha([na_rede(u, l), tuple(Vector(na_rede(u, l)) + Vector((l * 0.03, -0.13, 0)))], [0.02, 0.03])], 0.012, 1, 90) for l in LADOS for u in (-0.7, -0.5, -0.3, -0.1, 0.1, 0.3, 0.5, 0.7)])
peca(N, "amarelo", bola((0, -0.42, -1.06), (0.27, 0.1, 0.17), (0.5, 0, 0)))

# Churrasqueira de tijolo, encostada atrás, de frente para +z.
N = "churrasqueira"
tij = [[], []]
for fila in range(5):
    for k in range(6):
        x = -0.78 + k * 0.29 + (0.145 if fila % 2 else 0)
        if x < 0.78:
            tij[(fila + k) % 2].append(caixa((x, 0.09 + fila * 0.135, 0.0), (0.275, 0.12, 0.84), 0.02, seg=2))
peca(N, "tijolo", *tij[0])
peca(N, "tijolo2", *tij[1])
peca(N, "claro", caixa((-0.02, 0.36, 0.0), (1.6, 0.68, 0.8), 0.01), *[caixa((l * 0.72, 0.84, 0), (0.24, 0.2, 0.9), 0.035) for l in LADOS], caixa((0, 0.84, -0.38), (1.4, 0.2, 0.16), 0.03), caixa((0, 0.84, 0.41), (1.4, 0.2, 0.1), 0.03))
peca(N, "escuro", caixa((0, 0.78, 0.0), (1.24, 0.08, 0.72), 0.01))
peca(N, "brasa", *[bola((-0.5 + (k % 7) * 0.165 + 0.04 * math.sin(k * 5), 0.825, -0.2 + (k // 7) * 0.2 + 0.03 * math.cos(k * 3)), (0.075, 0.035, 0.065), (0, k, 0), 2) for k in range(21)])
peca(N, "metal", *[tubo([(-0.62, 0.965, -0.3 + k * 0.085), (0.62, 0.965, -0.3 + k * 0.085)], 0.011, 1, 6) for k in range(8)])
for i, (x, z) in enumerate(((-0.42, -0.05), (-0.14, -0.05))):
    for k, c in enumerate(("marrom", "vermelho", "marrom", "verde", "marrom")):
        peca(N, c, caixa((x, 1.015, z - 0.2 + k * 0.085), (0.1, 0.07, 0.075), 0.022, (0, 0, 0.1 * k), 3))
    peca(N, "metal", tubo([(x, 1.015, z - 0.27), (x, 1.015, z + 0.4)], 0.008, 1, 6))
peca(N, "marrom", bola((0.3, 1.01, -0.1), (0.2, 0.045, 0.14)), *[mecha([(0.14 + k * 0.1, 1.02, 0.12), (0.16 + k * 0.1, 1.03, 0.2), (0.14 + k * 0.1, 1.02, 0.28)], [0.03, 0.038, 0.03]) for k in range(4)])
peca(N, "tijolo", caixa((0, 1.0, -0.36), (1.62, 0.14, 0.2), 0.02), caixa((0.0, 1.5, -0.36), (0.5, 0.95, 0.24), 0.02))
peca(N, "claro", caixa((0, 2.0, -0.36), (0.62, 0.1, 0.34), 0.03))
peca(N, "fundo", caixa((0, 2.055, -0.36), (0.38, 0.02, 0.14), 0.005))

# ---------------------------------------------------------------- o fantasma do Muse (origem no quadril)

o = massa([bola((0, 0.91, -0.01), (0.43, 0.385, 0.40)), bola((0, 0.75, 0.03), (0.395, 0.26, 0.355)),
    torno([(0, -0.14), (0.31, -0.14), (0.345, -0.05), (0.315, 0.16), (0.29, 0.38), (0.325, 0.6), (0.36, 0.8), (0, 0.9)], s=(1, 1, 0.9)),
    mecha([(0, 1.24, -0.02), (0.02, 1.33, -0.05), (0.09, 1.38, -0.09)], [0.12, 0.065, 0.018])], 0.013, 6, 3600)
# A barra ondula, como um lençol.
for v in o.data.vertices:
    a, t = math.atan2(v.co.x, v.co.z), min(1, max(0, (0.32 - v.co.y) / 0.42))
    t *= t * (3 - 2 * t)
    q = 1 + 0.085 * t * math.cos(a * 6)
    v.co = (v.co.x * q, v.co.y + 0.075 * t * math.cos(a * 6 + 0.5), v.co.z * q)
peca("fantasma", "fantasma", o)
peca("fantasma_rosto", "rubor", *[bola((l * 0.262, -0.15, 0.29), (0.066, 0.042, 0.025), (0, l * 0.72, 0), 3) for l in LADOS])
peca("fantasma_braco", "fantasma", torno([(0, -0.09), (0.08, -0.05), (0.092, 0.15), (0.075, 0.7), (0.066, 0.95), (0, 1.02)], voltas=20))
peca("fantasma_mao", "fantasma", bola((0, 0, 0), (0.078, 0.085, 0.078), sub=3))

# Jardim em volta.
for i, (nome, x, z, k) in enumerate((("Tree_1_B", -12.2, -5.5, 1.1), ("Tree_1_C", 21.6, -4.4, 0.8), ("Tree_3_B", -12.6, 3.4, 0.9), ("Tree_1_A", 21.8, 5.0, 1.0))):
    floresta(nome, (x, -0.68, z), i * 1.3, k)
for i, (x, z) in enumerate(((-10.6, -1.0), (20.2, 0.8), (-10.4, 6.4), (19.6, -7.2), (8.2, 11.4), (-6.4, 11.6))):
    floresta("Bush_3_B" if i % 2 else "Bush_1_C", (x, -0.68, z), i * 0.9, 0.95 if i % 2 else 1.15)
    floresta(f"Rock_3_{'ABC'[i % 3]}", (x + 1.2, -0.66, z + 0.8), i * 1.7, 0.75)

# ---------------------------------------------------------------- exporta

TINTAS = ["#", "pele", "sombra", "rubor", "cabelo", "roupa", "barra", "punho", "manga", "calca", "tenis", "alca", "luz",
          "parede", "piso1", "piso2", "piso3", "fresta", "sofa", "sofa_escuro", "tapete", "tapete_borda", "tapete2", "tapete2_borda", "base", "iris", "fantasma"]
FIXAS = {
    "branco": 0xFFFFFF, "brilho": 0xFFFFFF, "escuro": 0x2B2340, "claro": 0xFFF6E9, "amarelo": 0xFFC233, "vermelho": 0xE8432E, "azul": 0x2E86DE,
    "verde": 0x2FA36B, "folha": 0x5CC46E, "rosa": 0xF08AB4, "roxo": 0x9B5DE5, "turquesa": 0x18A5A7, "metal": 0xD5D2E0, "madeira": 0xDE9650,
    "painel": 0xEDB070, "fundo": 0x7A4A33, "papelao": 0xC99562, "cadeira": 0x453A66, "boca": 0x7A2230, "tela": 0x9FE3FF,
    "gelo": 0xE8F6FF, "campo": 0x2F9E5B, "rosto": 0xF2C39B, "laranja": 0xFF9F2E, "abajur": 0xFFE2A8, "vidro": 0x9FC8E8,
    "tela_acesa": 0x9FE3FF, "ceu": 0xA8E2FF, "nuvem": 0xFFFFFF, "marrom": 0x8D5B3E,
    "bege": 0xD0A86E, "caqui": 0xA67C48, "deque": 0xC98242, "tijolo": 0xC05A3C, "tijolo2": 0xA94A30, "brasa": 0xFF6A1F,
}
# Brilho da superfície; a partir de 2, a cor acende sozinha.
ASPEREZA = {"escuro": 0.3, "iris": 0.25, "metal": 0.35, "amarelo": 0.5, "pele": 0.6, "cabelo": 0.55, "madeira": 0.6, "piso1": 0.5, "piso2": 0.5, "piso3": 0.5,
            "brilho": 2.6, "tela": 2.35, "gelo": 2.12, "abajur": 2.4, "vidro": 0.15, "tela_acesa": 2.3, "ceu": 2.2, "nuvem": 2.3, "brasa": 2.5, "luz": 3.0, "fantasma": 2.09}


def raios(n):
    r = []
    for i in range(n):
        h = (i + 0.5) / n
        q = math.sqrt(1 - h)
        a = i * 2.39996
        r.append((math.cos(a) * q, math.sin(a) * q, math.sqrt(h)))
    return r


RAIOS_AO = raios(20)


def luzes(co):
    """Quanto deste ponto do cabelo é mecha clara: fios que descem do alto da cabeça."""
    a = math.atan2(co.x, co.z)
    fio = math.sin(a * 17 + 1.9 * math.sin(a * 3 + 0.8) + 0.6 * math.sin(co.y * 6))
    perto = min(1, math.hypot(co.x, co.z) / 0.2)
    return max(0, fio * 0.95 - 0.05) * perto


def arvore(objs, mover=(0, 0, 0)):
    vs, fs = [], []
    m = Vector(mover)
    for o in objs:
        b = len(vs)
        vs += [v.co + m for v in o.data.vertices]
        fs += [[b + i for i in p.vertices] for p in o.data.polygons]
    return BVHTree.FromPolygons(vs, fs)


def oclusao(p, n, alcance, bvhs):
    u = n.orthogonal().normalized()
    v = n.cross(u)
    o = p + n * (alcance * 0.02)
    soma = 0.0
    for x, y, z in RAIOS_AO:
        d = u * x + v * y + n * z
        perto = min((h[3] for h in (b.ray_cast(o, d, alcance) for b in bvhs) if h[3] is not None), default=None)
        soma += 1 if perto is None else 0.35 + 0.65 * (perto / alcance) if perto > alcance * 0.5 else perto / alcance * 0.9
    return soma / len(RAIOS_AO)


def exportar(caminho):
    grupos = {}
    for o in FEITAS:
        grupos.setdefault(o.name.split(".")[0].split("|")[0], []).append(o)
    # A sala inteira sombreia a si mesma, como se a luz tivesse sido assada.
    juntos = {"sala_fundo": (0, 0, -5.6), "sala_meio": (0, 0, 0), "sala_frente": (0, 0, 5.6), "casco_2": (0, 0, 0), "chao_2": (0, 0, 0)}
    bv = {k: arvore(grupos[k], d) for k, d in juntos.items()}
    outros = {f"{a}_{n}": {"sala_fundo": (0, 0, -2.6 - 1.5 * n), "sala_meio": (0, 0, 0), "sala_frente": (0, 0, 2.6 + 1.5 * n), f"{b}_{n}": (0, 0, 0)} for n in (3, 4, 5) for a, b in (("casco", "chao"), ("chao", "casco"))}
    indice, blocos = [], []
    for nome, objs in grupos.items():
        desloca = Vector((0, 0, 0))
        if nome in juntos:
            arvores, alcance, desloca = list(bv.values()), 1.0, Vector(juntos[nome])
        elif nome in outros:
            arvores, alcance = [arvore(objs), *[arvore(grupos[k], d) for k, d in outros[nome].items()]], 1.0
        else:
            grande = nome.startswith(("tema", "mesa", "armario", "porta", "jardim", "vitrine", "palco", "cortina", "m_", "geladeira", "pebolim", "mesa_vidro", "varanda", "rede", "churrasqueira", "lixeira"))
            arvores, alcance = [arvore(objs)], 0.5 if grande else 0.13
        pos, nor, cor, uv, idx = [], [], [], [], []
        for o in objs:
            me = o.data
            tinta = o.name.split(".")[0].split("|")[1]
            if nome.startswith("braco") and tinta == "roupa":
                tinta = "manga"
            t = TINTAS.index(tinta) if tinta in TINTAS else 0
            fixa = FIXAS.get(tinta, 0xFFFFFF)
            fixa = (fixa >> 16, fixa >> 8 & 255, fixa & 255)
            aspereza = ASPEREZA.get(tinta, 0.85)
            cores = me.color_attributes["Cor"].data if tinta == "#" else None
            me.calc_loop_triangles()
            normais = me.corner_normals
            unicos, ao = {}, {}
            for tr in me.loop_triangles:
                for li in tr.loops:
                    vi, n = me.loops[li].vertex_index, normais[li].vector
                    c = tuple(int(x * 255 + 0.5) for x in cores[li].color[:3]) if cores else fixa
                    if tinta == "cabelo":
                        c = (int(luzes(me.vertices[vi].co) * 255) if nome.startswith("cabelo_") else 0,) * 3
                    k = (vi, round(n.x, 1), round(n.y, 1), round(n.z, 1), c)
                    if k not in unicos:
                        unicos[k] = len(pos) // 3
                        co = me.vertices[vi].co
                        a = ao.get(k[:4])
                        if a is None:
                            a = ao[k[:4]] = 1.0 if aspereza >= 2 or nome.startswith("olhos") else oclusao(co + desloca, n.normalized(), alcance, arvores)
                        pos += co[:]
                        nor += n[:]
                        cor += (*c, int(a * 255))
                        uv += (t, aspereza)
                    idx.append(unicos[k])
        nv = len(pos) // 3
        indice.append([nome, nv, len(idx)])
        blocos.append(struct.pack(f"<{nv * 3}f{nv * 3}f{nv * 2}f{nv * 4}B{len(idx)}I", *pos, *nor, *uv, *cor, *idx))
    cab = json.dumps(indice).encode()
    with open(caminho, "wb") as f:
        f.write(struct.pack("<I", len(cab)) + cab)
        for b in blocos:
            f.write(b)
    print("TRIANGULOS", {n: i // 3 for n, _, i in indice})


saida, blend = sys.argv[sys.argv.index("--") + 1:][:2]
bpy.data.objects.remove(BASE)
exportar(saida)
nomes = list(dict.fromkeys(o.name.split("|")[0] for o in FEITAS))
for o in FEITAS:
    i = nomes.index(o.name.split("|")[0])
    o.rotation_euler.x = math.pi / 2
    o.location = ((i % 10) * 3, (i // 10) * 3, 0) if not o.name.startswith(("casco", "chao", "sala", "tema", "jardim")) else (0, 40 + 20 * i, 0)
bpy.ops.wm.save_as_mainfile(filepath=blend, compress=True)
