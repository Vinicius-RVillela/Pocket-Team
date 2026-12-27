"""Imita o serviço de modelos gratuitos. Guarda em pasta/enviado.log o que recebeu."""
import http.server
import json
import os
import sys

pasta = sys.argv[1]


class Servico(http.server.BaseHTTPRequestHandler):
    def responder(self, dados):
        corpo = json.dumps(dados).encode()
        self.send_response(200)
        self.send_header("Content-Length", str(len(corpo)))
        self.end_headers()
        self.wfile.write(corpo)

    def do_GET(self):
        # O mesmo servidor faz as vezes do serviço de clima.
        if "name=" in self.path:
            vila = {"name": "Vila Teste", "admin1": "Estado", "country": "País", "latitude": -10.1, "longitude": -20.9}
            return self.responder({"results": [] if "nada" in self.path else [vila]})
        if "latitude=" in self.path:
            return self.responder({"current": json.load(open(pasta + "/tempo"))})
        if self.path.endswith("/key"):
            return self.responder({"data": {"free_model_daily_requests": {"used": 13, "limit": 50, "remaining": 37}}})
        self.responder({"data": []})

    def do_POST(self):
        corpo = self.rfile.read(int(self.headers["Content-Length"])).decode()
        with open(pasta + "/enviado.log", "a") as f:
            f.write(corpo + "\n")
        # O roteiro cria o arquivo "cota" para fingir que os pedidos grátis do dia acabaram.
        if os.path.exists(pasta + "/cota"):
            erro = json.dumps({"error": {"code": 429, "message": "free-models-per-day"}}).encode()
            self.send_response(429)
            self.send_header("Content-Length", str(len(erro)))
            self.end_headers()
            return self.wfile.write(erro)
        texto = '{"palavras": ["caneca"]}' if '\\"palavras\\"' in corpo else "O frete grátis vale para Minas, como diz [1]."
        self.responder({"choices": [{"message": {"content": texto}}]})

    def log_message(self, *_):
        pass


s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Servico)
with open(pasta + "/porta.nova", "w") as f:
    f.write(str(s.server_port))
os.rename(pasta + "/porta.nova", pasta + "/porta")
s.serve_forever()
