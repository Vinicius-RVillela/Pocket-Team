"""Monta o ícone: a foto com cantos redondos e o nome no centro.  python3 arte-fonte/icone.py"""
import subprocess
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont
AQUI = Path(__file__).parent
SAI = AQUI.parent / "godot/arte"
E = 2  # desenha no dobro e reduz: bordas lisas
fonte = subprocess.run(["fc-match", "-f", "%{file}|%{index}", "Inter Display:style=Black"], capture_output=True, text=True).stdout.split("|")
AMARELO, LARANJA, ROSA, ROXO, AZUL, VERDE = "#ffc917", "#ff7a1a", "#ff3d7f", "#9b4dff", "#18a8ff", "#1fc96b"
LINHAS = [("POCKET", 512, 156, [ROSA, LARANJA, AMARELO, VERDE, AZUL, ROXO]), ("TEAM", 662, 178, [AZUL, ROXO, ROSA, LARANJA])]

img = Image.open(AQUI / "pocket-team.jpg").convert("RGB").resize((1024 * E, 1024 * E), Image.LANCZOS).convert("RGBA")

def letra(c, tam, cor, contorno, giro):
    f = ImageFont.truetype(fonte[0], tam * E, index=int(fonte[1] or 0) & 0xFFFF)
    lado = tam * E * 2
    m = Image.new("RGBA", (lado, lado))
    ImageDraw.Draw(m).text((lado / 2, lado / 2 + tam * E * .36), c, font=f, fill=cor, anchor="ms", stroke_width=contorno * E, stroke_fill=cor)
    return m.rotate(giro, Image.BICUBIC, center=(lado / 2, lado / 2))

for passada in ["sombra", "escuro", "branco", "cor"]:
    camada = Image.new("RGBA", img.size)
    for texto, y, tam, cores in LINHAS:
        f = ImageFont.truetype(fonte[0], tam * E, index=int(fonte[1] or 0) & 0xFFFF)
        larg = [f.getlength(c) - 2 * E for c in texto]
        x = 512 * E - sum(larg) / 2
        for i, c in enumerate(texto):
            meio = (i - (len(texto) - 1) / 2) / len(texto)
            cor, borda = {"sombra": ("#0a0f3a", 24), "escuro": ("#1a1f5c", 24), "branco": ("#ffffff", 14), "cor": (cores[i], 1)}[passada]
            m = letra(c, tam, cor, borda, -meio * 14)
            dy = abs(meio) ** 2 * 70 + (12 if passada == "sombra" else 0)
            camada.alpha_composite(m, (int(x + larg[i] / 2 - m.width / 2), int((y + dy) * E - m.height / 2)))
            x += larg[i]
    if passada == "sombra":
        camada = camada.filter(ImageFilter.GaussianBlur(6 * E))
    img.alpha_composite(camada)

masc = Image.new("L", img.size)
ImageDraw.Draw(masc).rounded_rectangle([0, 0, img.width - 1, img.height - 1], 225 * E, fill=255)
img.putalpha(masc)
grande = img.resize((1024, 1024), Image.LANCZOS)
(SAI / "icones").mkdir(exist_ok=True)
for n in [512, 256, 128, 64, 48, 32]:
    grande.resize((n, n), Image.LANCZOS).save(SAI / f"icones/{n}.png", optimize=True)
