"""Um celular de mentira: pareia, assiste a mini câmera e conta os quadros."""
import http.client, json, ssl, struct, sys, time

porta, codigo, saida, segundos = int(sys.argv[1]), sys.argv[2], sys.argv[3], float(sys.argv[4])
tls = ssl._create_unverified_context()


def ligar():
    return http.client.HTTPSConnection("127.0.0.1", porta, context=tls, timeout=15)


c = ligar()
c.request("POST", "/c/parear", json.dumps({"codigo": codigo, "nome": "Teste"}), {"Content-Type": "application/json"})
chave = json.loads(c.getresponse().read())["chave"]
c = ligar()
c.request("GET", "/c/camera", headers={"Authorization": "Bearer " + chave})
r = c.getresponse()


def ler(n):
    dados = r.read(n)
    if len(dados) != n:
        raise SystemExit("o vídeo acabou antes da hora")
    return dados


horas, tamanhos, inicio = [], [], None
legenda, jpg = {}, b""
while inicio is None or time.monotonic() - inicio < segundos:
    pacote = ler(struct.unpack("<I", ler(4))[0])
    if not pacote:
        continue
    n = struct.unpack("<I", pacote[:4])[0]
    legenda, quadro = json.loads(pacote[4 : 4 + n]), pacote[4 + n :]
    if quadro:
        jpg = quadro
        agora = time.monotonic()
        inicio = inicio or agora
        horas.append(agora)
        tamanhos.append(len(quadro))
vaos = sorted(b - a for a, b in zip(horas, horas[1:]))
open(saida + "/camera-celular.jpg", "wb").write(jpg)
json.dump(
    {
        "quadros": len(horas),
        "por_segundo": round((len(horas) - 1) / (horas[-1] - horas[0]), 1),
        "vao_tipico_ms": round(vaos[len(vaos) // 2] * 1000),
        "vao_95_ms": round(vaos[int(len(vaos) * 0.95)] * 1000),
        "vao_maior_ms": round(vaos[-1] * 1000),
        "kb_por_quadro": round(sum(tamanhos) / len(tamanhos) / 1024),
        "legenda": legenda,
    },
    open(saida + "/camera.json", "w"),
    ensure_ascii=False,
)
