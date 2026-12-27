"""Atualização inteira pela API, dentro da caixa: python3 /codigo/godot/testes/atualiza.py
Espera em /programa: a 1.0.1 instalada (ou a que DE disser) e, em /programa/guardadas, o pacote da 1.6.0."""
import json, os, shutil, signal, sqlite3, subprocess, sys, time, urllib.error, urllib.request
DE = os.environ.get("DE", "1.0.1"); R = "/programa"; B = os.environ["XDG_RUNTIME_DIR"] + "/app"; D = B + "/dados"
VER = R + "/versoes do MY EQUIP IA"
falhou = 0

def ok(oque, certo, extra=""):
    global falhou
    print("  ok     " if certo else "  FALHOU ", oque, "" if certo else extra, flush=True)
    falhou += not certo

def ate(oque, f, t=20):
    fim = time.time() + t
    while time.time() < fim:
        if f(): return ok(oque, True)
        time.sleep(.05)
    ok(oque, False, "(demorou)")

os.makedirs(B, exist_ok=True)
for n in ["claude", "avisador"]:
    shutil.copy(f"/codigo/backend/tests/{n}-falso.sh", f"{B}/{n}-falso"); os.chmod(f"{B}/{n}-falso", 0o755)
open(B + "/terminal", "w").write('#!/bin/sh\nexec "$@"\n'); os.chmod(B + "/terminal", 0o755)
amb = dict(os.environ, EQUIPE_CLAUDIO_RUNTIME_DIR=B, EQUIPE_CLAUDIO_DATA_DIR=D, CLAUDE_CONFIG_DIR=B + "/claude", EQUIPE_CLAUDIO_CLAUDE_BIN=B + "/claude-falso",
    EQUIPE_CLAUDIO_AVISAR=B + "/avisador-falso", EQUIPE_CLAUDIO_SECRET_TOOL="/bin/false", EQUIPE_CLAUDIO_ABRIR="/bin/true", EQUIPE_CLAUDIO_ACORDADO="/bin/false", EQUIPE_CLAUDIO_TERMINAL=B + "/terminal",
    EQUIPE_CLAUDIO_LIXEIRA="/bin/false", EQUIPE_CLAUDIO_ANTIVIRUS="/bin/false", EQUIPE_CLAUDIO_IAS="/bin/false", EQUIPE_CLAUDIO_RELOGIO_MS="100", EQUIPE_CLAUDIO_RAIZ=R, EQUIPE_CLAUDIO_OPENROUTER_URL="http://127.0.0.1:9")

class Motor:
    def __init__(s):
        s.p = subprocess.Popen([R + "/atual/equipe-claudiod"], env=amb, stderr=open(B + "/motor.log", "a"))
        for _ in range(200):
            try:
                s.c = json.load(open(B + "/conexao.json"))
                if s.c["pid"] == s.p.pid: return
            except (OSError, ValueError): pass
            time.sleep(.05)
        raise SystemExit("o motor não abriu: " + open(B + "/motor.log").read()[-600:])
    def q(s, m, u, x=None):
        r = urllib.request.Request(s.c["url"] + u, method=m, data=None if x is None else json.dumps(x).encode(), headers={"Authorization": "Bearer " + s.c["token"], "Content-Type": "application/json"})
        try: v = urllib.request.urlopen(r, timeout=60); return v.status, json.loads(v.read() or b"null")
        except urllib.error.HTTPError as e: return e.code, json.loads(e.read() or b"null")
    def ver(s, u): return s.q("GET", u)[1]
    def fim(s): s.p.send_signal(signal.SIGTERM); s.p.wait(20)

def sem_nada_mudado(m, por, trecho):
    ate(por + ": explica", lambda: trecho in ((m.ver("/v1/atualizacoes")["andamento"] or {}).get("erro") or ""), 60)
    sobra = [n for n in os.listdir(R + "/instalado") if n != DE]
    ok(por + ": nada mudou", os.readlink(R + "/atual") == "instalado/" + DE and not sobra and not os.path.exists(D + "/ensaio") and not os.path.exists(D + "/login-pendente"),
       f"{os.readlink(R + '/atual')} {sobra} {m.ver('/v1/atualizacoes')['andamento']}")
    ok(por + ": a equipe segue livre", m.ver("/v1/fila")["pausa"] is None)

m = Motor()
v = m.ver("/v1/atualizacoes")
ok("a atual é a 1.0.1 e não há nova", v["atual"] == DE and v["nova"] is None and len(v["versoes"]) == 1, v)
# Conversas de antes.
m.q("POST", "/v1/projetos", {"nome": "Loja"})
m.q("POST", "/v1/projetos/1/equipe", {"tipo": "desenvolvimento"})
ags = m.ver("/v1/projetos/1/agentes")
s = m.q("POST", "/v1/projetos/1/sessoes", {"titulo": "antiga", "agente_id": ags[1]["id"]})[1]["id"]
m.q("POST", f"/v1/sessoes/{s}/mensagens", {"texto": "guarde isto"})
ate("há uma conversa", lambda: len(m.ver(f"/v1/sessoes/{s}/mensagens")) == 2)
antes = m.ver(f"/v1/sessoes/{s}/mensagens")
os.makedirs(D + "/areas/1", exist_ok=True); open(D + "/areas/1/trabalho.txt", "w").write("feito pela equipe")
os.makedirs(D + "/copias", exist_ok=True); open(D + "/copias/x-teste", "w").write("antes")
os.makedirs(D + "/firefox", exist_ok=True); open(D + "/firefox/cookies", "w").write("LOGIN")

# Pacotes ruins ficam de fora, com o motivo.
os.makedirs(VER + "/1.6.0"); open(VER + "/1.6.0/versao.json", "w").write("{")
os.makedirs(VER + "/quebrada"); json.dump({"versao": "../../x", "sha256": "0"}, open(VER + "/quebrada/versao.json", "w"))
v = m.ver("/v1/atualizacoes"); ok("recusa pacote incompleto", v["nova"] is None and len(v["recusadas"]) == 2, v)
shutil.rmtree(VER + "/1.6.0"); shutil.rmtree(VER + "/quebrada")

G = R + "/guardadas/1.6.0"; N = VER + "/1.6.0"
shutil.copytree(G, N)
v = m.ver("/v1/atualizacoes"); ok("acha a 1.6.0", (v["nova"] or {}).get("versao") == "1.6.0", v)
ok("versão que não existe", m.q("POST", "/v1/atualizacoes", {"versao": "3.0.0"})[0] == 404)
ok("não volta para trás", m.q("POST", "/v1/atualizacoes", {"versao": DE})[0] == 409)
pedir = lambda: m.q("POST", "/v1/atualizacoes", {"versao": "1.6.0"})

# Trabalhando: espera.
m.q("POST", f"/v1/sessoes/{s}/mensagens", {"texto": "LENTO"})
ate("trabalhando", lambda: any(e["estado"] == "rodando" for e in m.ver("/v1/fila")["execucoes"]))
c, r = pedir(); ok("não atualiza com a equipe trabalhando", c == 409 and "trabalhando" in r["erro"]["mensagem"], r)
m.q("POST", "/v1/fila/parar"); ate("parou", lambda: not m.ver("/v1/fila")["execucoes"])
antes = m.ver(f"/v1/sessoes/{s}/mensagens")

# Arquivo alterado.
with open(N + "/programa.tar.zst", "r+b") as f: f.seek(1000); f.write(b"trocado")
ok("começa", pedir()[0] == 202); sem_nada_mudado(m, "arquivo alterado", "defeito ou foi alterado")
shutil.copy(G + "/programa.tar.zst", N)

# Sem onde guardar a cópia.
os.rename(D + "/backups", D + "/b2"); open(D + "/backups", "w").close()
pedir(); sem_nada_mudado(m, "cópia impossível", "cópia de segurança falhou")
os.remove(D + "/backups"); os.rename(D + "/b2", D + "/backups")

# Versão que não abre, versão que perde dados, atalho dentro e janela com defeito.
def pacote(mexer):
    t = "/tmp/p"; shutil.rmtree(t, ignore_errors=True); os.makedirs(t)
    subprocess.run(["tar", "--zstd", "-xf", G + "/programa.tar.zst", "-C", t], check=True); mexer(t)
    subprocess.run(["tar", "--zstd", "-cf", N + "/programa.tar.zst", "-C", t, "equipe-claudiod", "godot"], check=True)
    f = json.load(open(G + "/versao.json")); f["sha256"] = subprocess.run(["sha256sum", N + "/programa.tar.zst"], capture_output=True, text=True).stdout[:64]
    json.dump(f, open(N + "/versao.json", "w"))
def motor(texto):
    def f(t): os.remove(t + "/equipe-claudiod"); open(t + "/equipe-claudiod", "w").write(texto); os.chmod(t + "/equipe-claudiod", 0o755)
    return f
pacote(motor("#!/bin/sh\nexit 3\n")); pedir(); sem_nada_mudado(m, "motor que não abre", "não abriu com os seus dados")
apaga = ('#!/usr/bin/python3\nimport json,os,signal,sqlite3,time\nb=os.environ["EQUIPE_CLAUDIO_RUNTIME_DIR"]\nc=sqlite3.connect(b+"/dados/equipe.db");c.execute("DELETE FROM mensagens");c.commit();c.close()\n'
         'json.dump({"url":"http://127.0.0.1:1","token":"x","pid":os.getpid(),"versao":"1.6.0"},open(b+"/conexao.json","w"))\nsignal.pause()\n')
pacote(motor(apaga)); pedir(); sem_nada_mudado(m, "versão que apaga conversas", "perderia parte")
pacote(lambda t: os.symlink("/etc", t + "/godot/fora")); pedir(); sem_nada_mudado(m, "atalho para fora", "defeito ou foi alterado")
pacote(lambda t: open(t + "/godot/principal.gd", "a").write("\nfunc x(:\n")); pedir(); sem_nada_mudado(m, "janela com defeito", "a janela tem um defeito")
ok("tentativa que falhou não deixa cópia fixa", not [c for c in m.ver("/v1/backup")["copias"] if c["versao"]])
ok("as conversas de verdade estão iguais", m.ver(f"/v1/sessoes/{s}/mensagens") == antes)
shutil.rmtree(N); shutil.copytree(G, N)

# Uma sala na pasta do próprio programa não alcança as versões, nem com "Sempre".
m.q("PATCH", "/v1/projetos/1", {"pasta": R})
def escrever(alvo):
    open(B + "/quadro.log", "w").close()
    open(B + "/roteiro", "w").write("permissao " + json.dumps({"tool_name": "Write", "input": {"file_path": alvo, "content": "x"}}) + "\n")
    m.q("POST", f"/v1/sessoes/{s}/mensagens", {"texto": "ROTEIRO"}); time.sleep(.2)
    fim = time.time() + 10
    while time.time() < fim:
        pend = [p for p in m.ver("/v1/aprovacoes") if p["estado"] == "pendente"]
        if pend: return pend[0]
        if open(B + "/quadro.log").read().strip() and not m.ver("/v1/fila")["execucoes"]: break
        time.sleep(.05)
    return "negada" if "fechada para os agentes" in open(B + "/quadro.log").read() else open(B + "/quadro.log").read()
p = escrever(R + "/comum.txt")
ok("arquivo comum da sala pede permissão", isinstance(p, dict), p)
if isinstance(p, dict): print("  sempre:", m.q("POST", f"/v1/aprovacoes/{p['id']}", {"permitir": True, "lembrar": True})[0])
ate("respondido", lambda: not m.ver("/v1/fila")["execucoes"])
for alvo in ["versoes do MY EQUIP IA/9.9.9/versao.json", "atualizacoes/9.9.9/versao.json", "instalado/" + DE + "/equipe-claudiod", "atual/godot/principal.gd", "abrir.sh", "guardadas/../instalado/voltar"]:
    r = escrever(R + "/" + alvo); ok("agente não escreve em " + alvo, r == "negada", r)
m.q("PATCH", "/v1/projetos/1", {"teste_comando": "touch vazou"}); m.q("POST", "/v1/projetos/1/testes")
ate("teste na raiz do programa é recusado", lambda: "próprio programa" in json.dumps(m.ver("/v1/projetos/1/testes")[0], ensure_ascii=False))
ok("e nada rodou", not os.path.exists(R + "/vazou"))
antes = m.ver(f"/v1/sessoes/{s}/mensagens")

# O programa fecha no meio do ensaio.
pedir(); ate("no meio do ensaio", lambda: os.path.isdir(D + "/ensaio"), 40)
m.fim(); ok("fecha no meio e segue na 1.0.1", os.readlink(R + "/atual") == "instalado/" + DE and not os.path.exists(D + "/login-pendente"))
m = Motor(); ok("reabre com as conversas", m.c["versao"] == DE and m.ver(f"/v1/sessoes/{s}/mensagens") == antes and m.ver("/v1/fila")["pausa"] is None)

# Agora vale.
ok("começa a troca", pedir()[0] == 202); ok("uma por vez", pedir()[0] == 409)
ate("pronta", lambda: (m.ver("/v1/atualizacoes")["andamento"] or {}).get("pronta") == R + "/abrir.sh", 90)
print("  depois:", m.ver("/v1/atualizacoes")["andamento"])
ok("aponta para a 1.6.0 e guarda a 1.0.1", os.readlink(R + "/atual") == "instalado/1.6.0" and os.path.exists(R + "/instalado/" + DE + "/equipe-claudiod"))
fixas = [c for c in m.ver("/v1/backup")["copias"] if c["versao"] == DE]
ok("há a cópia de antes da troca", len(fixas) >= 1, m.ver("/v1/backup"))
cop = D + "/backups/" + fixas[0]["nome"]
nomes = subprocess.run(f"tar --zstd -tf {cop}/areas.tar.zst; tar --zstd -tf {cop}/mudancas.tar.zst; ls {cop}", shell=True, capture_output=True, text=True).stdout
ok("a cópia tem arquivos e mudanças, sem o Firefox", "trabalho.txt" in nomes and "x-teste" in nomes and "cookies" not in nomes, nomes)
m.fim()

m = Motor()
ok("abriu na 1.6.0", m.c["versao"] == "1.6.0")
ok("as conversas vieram junto", m.ver(f"/v1/sessoes/{s}/mensagens") == antes)
ok("não oferece ela mesma", m.ver("/v1/atualizacoes")["nova"] is None)
ok("pede o login de novo", m.ver("/v1/contas") == [{"id": "claude", "nome": "Claude", "pendente": True}] and m.ver("/v1/fila")["pausa"]["motivo"] == "login")
chamadas = lambda: open(B + "/args.log").read().count("\n")
n = chamadas(); m.q("POST", f"/v1/sessoes/{s}/mensagens", {"texto": "depois"}); m.q("POST", "/v1/fila/retomar"); time.sleep(.7)
ok("Continuar não fura o login", chamadas() == n and m.ver("/v1/fila")["pausa"]["motivo"] == "login")
logins = lambda: open(B + "/login.log").read().split() if os.path.exists(B + "/login.log") else []
open(B + "/recusa", "w").close(); m.q("POST", "/v1/contas/claude/entrar"); ate("tentou entrar", lambda: len(logins()) == 1); time.sleep(.8)
ok("login cancelado continua pedindo", m.ver("/v1/contas")[0]["pendente"] and chamadas() == n)
m.fim(); m = Motor(); ok("pede também depois de fechar e abrir", m.ver("/v1/fila")["pausa"]["motivo"] == "login")
os.remove(B + "/recusa")
ate("tenta de novo", lambda: m.q("POST", "/v1/contas/claude/entrar")[0] == 202)
ate("entrou", lambda: not m.ver("/v1/contas")[0]["pendente"])
ok("a fila espera o Continuar, como em toda abertura", m.ver("/v1/fila")["pausa"]["motivo"] == "reinicio")
m.q("POST", "/v1/fila/retomar"); ate("a conversa segue na versão nova", lambda: len(m.ver(f"/v1/sessoes/{s}/mensagens")) == len(antes) + 2)
ok("nunca saiu da conta", "LOGOUT" not in logins())
guardou = subprocess.run(["grep", "-rl", "x@y.z", D], capture_output=True, text=True).stdout
ok("o e-mail da conta não foi guardado", not guardou, guardou)
# As cópias diárias não empurram a fixa para fora.
for i in range(9):
    x = f"{D}/backups/equipe-2020-01-0{i+1}-0000"; os.makedirs(x); shutil.copy(cop + "/equipe.db", x)
m.q("POST", "/v1/backup"); l = m.ver("/v1/backup")["copias"]
ok("a limpeza guarda 7 e a fixa", len([c for c in l if not c["versao"]]) == 7 and any(c["versao"] for c in l), [c["nome"] for c in l])

# Voltar.
volta = lambda r: subprocess.run([R + "/abrir.sh", "--voltar"], input=r, env=amb, capture_output=True, text=True)
ok("não volta com o programa aberto", volta("s\n").returncode == 1 and os.readlink(R + "/atual") == "instalado/1.6.0")
m.fim(); ok("não volta sem o sim", "Nada mudou" in volta("n\n").stdout)
r = volta("s\n"); ok("volta", r.returncode == 0 and os.readlink(R + "/atual") == "instalado/" + DE, r)
m = Motor(); ok("a 1.0.1 abre com as conversas daquele dia", m.c["versao"] == DE and m.ver(f"/v1/sessoes/{s}/mensagens") == antes)
ok("o banco da versão nova ficou guardado", any(n.startswith("equipe-antes-") and "versao" not in n for n in os.listdir(D)), os.listdir(D))
m.fim()
print("RESULTADO:", "FALHOU" if falhou else "passou"); sys.exit(bool(falhou))
