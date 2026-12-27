"""Gera os sons do escritório em arte/sons. Tudo sintetizado aqui: não há gravação de ninguém.
Rodar: python3 modelos/sons.py"""
import os, wave
import numpy as np

T = 22050
g = np.random.default_rng(7)
aqui = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../arte/sons")


def t(s): return np.arange(int(T * s)) / T
def cai(x, k): return np.exp(-x * k)


def filtra(x, corte, alto=False):
    f = np.fft.rfft(x)
    h = np.fft.rfftfreq(len(x), 1 / T)
    baixa = 1 / (1 + (h / corte) ** 4)
    return np.fft.irfft(f * (1 - baixa if alto else baixa), len(x))


def nota(f, s, k, partes):
    x = t(s)
    return sum(a * np.sin(2 * np.pi * f * m * x) * cai(x, k * q) for m, a, q in partes) * np.minimum(x * 400, 1)


def junta(s, *partes):
    r = np.zeros(int(T * s))
    for quando, x in partes:
        i = int(T * quando)
        n = min(len(x), len(r) - i)
        r[i:i + n] += x[:n]
    return r


def salva(nome, x, pico=0.8, borda=True):
    if borda:
        n = min(200, len(x) // 4)
        x[-n:] *= np.linspace(1, 0, n)
    x = x / np.abs(x).max() * pico
    with wave.open(f"{aqui}/{nome}.wav", "wb") as w:
        w.setparams((1, 2, T, 0, "NONE", ""))
        w.writeframes((x * 32767).astype("<i2").tobytes())


SINO = [(1, 1, 1), (2.76, .45, 1.8), (5.4, .2, 3)]
MADEIRA = [(1, 1, 1), (3.93, .3, 3.5), (9.2, .08, 7)]
SUAVE = [(1, 1, 1), (2, .25, 1.4), (3, .06, 2)]

for i in range(4):
    x = t(.07)
    c = filtra(g.normal(size=len(x)), 1400 + 260 * i, True) * cai(x, 160)
    corpo = np.sin(2 * np.pi * (185 + 22 * i) * x) * cai(x, 90) * .5
    volta = junta(.07, (.034, c[:int(T * .03)] * .3))
    salva(f"tecla{i}", c * .5 + corpo + volta, .6)
for i in range(3):
    x = t(.11)
    salva(f"passo{i}", filtra(g.normal(size=len(x)), 420 + 90 * i) * cai(x, 45) + np.sin(2 * np.pi * (82 + 9 * i) * x) * cai(x, 38) * .5, .6)
for nome, p, k in (("sino", SINO, 4), ("marimba", MADEIRA, 8), ("suave", SUAVE, 5)):
    salva(f"chamado_{nome}", junta(1.1, (0, nota(659.3, .9, k, p)), (.17, nota(880, .9, k, p))))
    salva(f"pronta_{nome}", junta(1.9, *[(j * .13, nota(f, 1.3, k * .8, p)) for j, f in enumerate((523.3, 659.3, 784, 1046.5))]))
x = t(.16)
salva("mensagem", np.sin(2 * np.pi * np.cumsum(420 + 500 * np.minimum(x / .07, 1)) / T) * cai(x, 26) * np.minimum(x * 300, 1), .6)
x = t(.2)
salva("papel", filtra(filtra(g.normal(size=len(x)), 5200), 1500, True) * np.sin(np.pi * x / .2) ** 2 * (.55 + .45 * np.sin(2 * np.pi * 31 * x)), .5)
x = t(.035)
salva("clique", np.sin(2 * np.pi * 1250 * x) * cai(x, 190) + g.normal(size=len(x)) * cai(x, 420) * .3, .5)
# Vento leve e passarinhos, num laço de oito segundos sem emenda.
n = int(T * 8)
x = np.arange(n) / T
vento = filtra(g.normal(size=n), 330) * (1 + .4 * np.sin(2 * np.pi * x / 8))
vento /= np.abs(vento).max()
aves = np.zeros(n)
for _ in range(9):
    i = int(g.uniform(.3, 7.2) * T)
    b = g.uniform(2300, 3600)
    for k in range(int(g.integers(2, 5))):
        s = t(.075)
        pio = np.sin(2 * np.pi * np.cumsum(b + 650 * np.sin(np.pi * s / .075)) / T) * np.sin(np.pi * s / .075) ** 2
        j = i + int(k * .11 * T)
        if j + len(pio) < n:
            aves[j:j + len(pio)] += pio * g.uniform(.1, .28)
salva("ambiente", vento * .5 + aves, .5, False)

# O menu: passar por cima, escolher e abrir ou fechar.
salva("menu_passa", nota(1318.5, .09, 30, SUAVE), .35)
salva("menu_escolhe", junta(.34, (0, nota(587.3, .3, 12, MADEIRA)), (.055, nota(880, .28, 12, MADEIRA))), .7)
x = t(.3)
sobe = np.sin(2 * np.pi * np.cumsum(260 + 520 * (x / .3) ** 1.5) / T) * np.sin(np.pi * x / .3) ** 1.5 * .5
salva("menu_abre", sobe + filtra(g.normal(size=len(x)), 2600) * np.sin(np.pi * x / .3) ** 2 * .35, .55)
