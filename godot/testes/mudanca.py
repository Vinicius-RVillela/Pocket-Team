"""A pasta MY-EQUIP-IA vira Pocket Team, e a volta para a versão antiga. Dentro da caixa, com a tela virtual:
  testes/caixa.sh pasta dbus-run-session -- sh /codigo/godot/testes/virtual.sh python3 /codigo/godot/testes/mudanca.py
Espera em /programa: MY-EQUIP-IA com a DE instalada e, em guardadas, o pacote da ATE."""
import json, os, shutil, signal, subprocess, sys, time, urllib.request
DE, ATE = os.environ["DE"], os.environ["ATE"]
H = "/programa/casa"; V = H + "/MY-EQUIP-IA"; N = H + "/Pocket Team"; B = os.environ["XDG_RUNTIME_DIR"] + "/app"; D = B + "/dados"
falhou = 0

def ok(oque, certo, extra=""):
    global falhou
    print("  ok     " if certo else "  FALHOU ", oque, "" if certo else extra, flush=True); falhou += not certo

def ate(f, t=40):
    fim = time.time() + t
    while time.time() < fim:
        try:
            if f(): return True
        except (OSError, ValueError, KeyError): pass
        time.sleep(.1)
    return False

os.makedirs(H, exist_ok=True); os.makedirs(B, exist_ok=True)
for n in ["instalado", "atualizacoes", "versoes do MY EQUIP IA", "abrir.sh", "atual"]:
    os.makedirs(V, exist_ok=True); os.rename("/programa/" + n, V + "/" + n)
shutil.copytree("/programa/guardadas/" + ATE, V + "/atualizacoes/" + ATE)
A = H + "/.local/share/applications/my-equip-ia.desktop"; os.makedirs(os.path.dirname(A))
open(A, "w").write(f'[Desktop Entry]\nType=Application\nName=MY EQUIP IA\nComment=Sua equipe\nExec="{V}/abrir.sh"\nIcon=my-equip-ia\nCategories=Development;\nTerminal=false\nStartupWMClass=Equipe Cláudio\n')
for n in ["claude", "avisador"]:
    shutil.copy(f"/codigo/backend/tests/{n}-falso.sh", f"{B}/{n}-falso"); os.chmod(f"{B}/{n}-falso", 0o755)
F = "/bin/false"
amb = dict(os.environ, HOME=H, EQUIPE_CLAUDIO_RUNTIME_DIR=B, EQUIPE_CLAUDIO_DATA_DIR=D, CLAUDE_CONFIG_DIR=B + "/claude", EQUIPE_CLAUDIO_CLAUDE_BIN=B + "/claude-falso",
    EQUIPE_CLAUDIO_AVISAR=B + "/avisador-falso", EQUIPE_CLAUDIO_SECRET_TOOL=F, EQUIPE_CLAUDIO_ABRIR="/bin/true", EQUIPE_CLAUDIO_ACORDADO=F, EQUIPE_CLAUDIO_TERMINAL=F, EQUIPE_CLAUDIO_ATUALIZACOES=F,
    EQUIPE_CLAUDIO_LIXEIRA=F, EQUIPE_CLAUDIO_ANTIVIRUS=F, EQUIPE_CLAUDIO_IAS=F, EQUIPE_CLAUDIO_SEM_TUTORIAL="1", EQUIPE_CLAUDIO_OPENROUTER_URL="http://127.0.0.1:9",
    EQUIPE_CLAUDIO_SKILLS=B + "/skills", EQUIPE_CLAUDIO_OBSIDIAN=B + "/obsidian", FOTOS="/programa/fotos")
C = lambda: json.load(open(B + "/conexao.json"))

def q(m, u, x=None):
    r = urllib.request.Request(C()["url"] + u, method=m, data=None if x is None else json.dumps(x).encode(), headers={"Authorization": "Bearer " + C()["token"], "Content-Type": "application/json"})
    return json.loads(urllib.request.urlopen(r, timeout=30).read() or b"null")

class Janela:
    """O programa aberto como a pessoa abre: pelo atalho do menu ou pelo abrir.sh."""
    def __init__(s, caminho):
        s.log = open(B + "/janela.log", "w+")
        s.p = subprocess.Popen([caminho, "--audio-driver", "Dummy", "--resolution", "1200x760"], env=amb, stdout=s.log, stderr=s.log, start_new_session=True)
        s.abriu = ate(lambda: C()["pid"] and q("GET", "/v1/saude") is not None)
        time.sleep(1.5)
    def janelas(s): return subprocess.run(["pgrep", "-af", "bin/godot"], capture_output=True, text=True).stdout
    def erros(s): s.log.flush(); return [l for l in open(B + "/janela.log") if "SCRIPT ERROR" in l]
    def fim(s):
        os.killpg(s.p.pid, signal.SIGTERM); s.p.wait(20)
        subprocess.run(["pkill", "-TERM", "godot-bin"]); subprocess.run(["pkill", "-TERM", "equipe-claudiod"]); ate(lambda: not os.path.exists(B + "/conexao.json"), 15)

exec_do_atalho = lambda: next(l for l in open(A) if l.startswith("Exec="))[5:].strip().strip('"')
salas = lambda: [p["nome"] for p in q("GET", "/v1/projetos")]

j = Janela(exec_do_atalho()); ok(f"a {DE} abre pelo atalho", j.abriu and C()["versao"] == DE)
q("POST", "/v1/projetos", {"nome": "Loja"})
q("POST", "/v1/atualizacoes", {"versao": ATE})
ok(f"a janela da {DE} troca sozinha para a {ATE}", ate(lambda: C()["versao"] == ATE and q("GET", "/v1/saude") is not None, 60)); time.sleep(3)
ok("e a antiga se fecha", j.janelas().count("--path") == 1 and N + "/instalado/" + ATE in j.janelas(), j.janelas())
j.fim()

j = Janela(V + "/abrir.sh"); ok(f"a {ATE} abre pelo caminho antigo", j.abriu and C()["versao"] == ATE)
ok("a pasta agora é Pocket Team", os.path.isdir(N) and not os.path.islink(N) and os.path.islink(V) and os.path.realpath(V) == N)
ok("a pasta de versões também", os.path.isdir(N + "/versoes do Pocket Team") and not os.path.exists(N + "/versoes do MY EQUIP IA"))
t = open(A).read(); ok("o menu mostra Pocket Team com o ícone novo", "Name=Pocket Team" in t and "Icon=pocket-team" in t and exec_do_atalho() == N + "/abrir.sh", t)
ok("o ícone está no lugar", all(os.path.getsize(f"{H}/.local/share/icons/hicolor/{x}x{x}/apps/pocket-team.png") > 500 for x in (48, 128, 256)))
ok("a janela roda da pasta nova", N + "/instalado/" + ATE in j.janelas(), j.janelas())
ok("a sala veio junto", salas() == ["Loja"], salas()); ok("sem erro", not j.erros(), j.erros())
v = q("GET", "/v1/atualizacoes"); ok("encontra as versões na pasta nova", v["atual"] == ATE and v["nova"] is None and {x["versao"] for x in v["versoes"]} >= {DE, ATE}, v)
j.fim()

j = Janela(exec_do_atalho()); ok("abre de novo pelo atalho novo, sem mudar mais nada", j.abriu and C()["versao"] == ATE and open(A).read() == t and not j.erros()); j.fim()

r = subprocess.run([N + "/abrir.sh", "--voltar"], input="s\n", env=amb, capture_output=True, text=True)
ok("volta para a versão antiga", r.returncode == 0 and os.readlink(N + "/atual") == "instalado/" + DE, r)
for quem, caminho in (("atalho novo", exec_do_atalho()), ("caminho antigo", V + "/abrir.sh")):
    j = Janela(caminho); ok(f"a {DE} abre na pasta nova pelo {quem}", j.abriu and C()["versao"] == DE and salas() == ["Loja"] and not j.erros(), j.erros())
    v = q("GET", "/v1/atualizacoes"); ok("e oferece a nova de novo", (v["nova"] or {}).get("versao") == ATE, v)
    if quem == "caminho antigo":
        q("POST", "/v1/atualizacoes", {"versao": ATE}); ok("atualiza outra vez", ate(lambda: C()["versao"] == ATE and q("GET", "/v1/saude") is not None, 60)); time.sleep(2)
    j.fim()
j = Janela(V + "/abrir.sh"); ok(f"e a {ATE} abre com tudo", j.abriu and C()["versao"] == ATE and salas() == ["Loja"] and not j.erros() and os.path.islink(V)); j.fim()
print("RESULTADO:", "FALHOU" if falhou else "passou"); sys.exit(bool(falhou))
