#!/usr/bin/env python3
"""Grava o aplicativo de verdade em um Mac. Uso: gravar_mac.py ROTEIRO SAIDA BINARIOS ENTRADA MODELO ACOES.json"""
import json, os, signal, socket, subprocess, sys, tempfile, time, shutil
rot, saida, binarios, entrada, modelo, acoes = map(os.path.abspath, sys.argv[1:])
os.makedirs(saida, exist_ok=True)
tmp = tempfile.mkdtemp(prefix="gravador.")
tmp = os.path.realpath(tmp)
for d in ("home", "tmp"): os.mkdir(f"{tmp}/{d}", 0o700)
projeto = f"{tmp}/loja"; shutil.copytree(f"{rot}/projeto", projeto)
with socket.socket() as s: s.bind(("127.0.0.1", 0)); porta = s.getsockname()[1]
env = {"PATH": "/usr/bin:/bin", "SHELL": "/bin/sh", "LC_ALL": "en_US.UTF-8", "HOME": f"{tmp}/home", "CFFIXED_USER_HOME": f"{tmp}/home",
       "TMPDIR": f"{tmp}/tmp/", "BLOODYWERK_HOME": f"{tmp}/perfil"}
reg = f"{saida}/modelo.jsonl"; open(reg, "w").close()
filhos = [subprocess.Popen([sys.executable, modelo, f"{rot}/roteiro.json", str(porta), reg])]
def rpc(m, arg):
    r = subprocess.run([f"{binarios}/werk", "rpc", m, json.dumps([arg])], env=env, cwd=projeto, capture_output=True, text=True, timeout=60, stdin=subprocess.DEVNULL)
    d = json.loads(r.stdout or "{}")
    if not d.get("ok"): raise SystemExit(f"{m}: {r.stdout}{r.stderr}")
    return d["value"]
subprocess.run(["git", "init", "-q", projeto], env=env, check=True)
time.sleep(1)
nome = json.load(open(f"{rot}/roteiro.json"))["modelo"]
conf = rpc("addCredential", {"name": "Modelo de teste", "providerId": "lmstudio", "baseURL": f"http://127.0.0.1:{porta}/v1"})
rpc("addModels", [{"kind": "catalog", "providerId": "lmstudio", "modelId": nome, "credentialId": conf["credentials"][0]["id"]}])
plano = json.load(open(acoes))
json.dump({**plano["janela"], "maximized": False}, open(f"{tmp}/perfil/window-bounds.json", "w"))
def ent(*a): return subprocess.run([entrada, *map(str, a)], capture_output=True, text=True).stdout
log = open(f"{saida}/app.log", "w")
print(ent('tela'))
app = subprocess.Popen([f"{binarios}/BloodyWerk", "--project", projeto], env=env, cwd=projeto, stdout=log, stderr=log); filhos.append(app)
marcas = {}
try:
    time.sleep(8); print(ent("janelas")); ent("arvore", "BloodyWerk")
    video = None
    if plano.get("segundos"):
        video = subprocess.Popen(["screencapture", "-v", "-x", "-V", str(plano["segundos"]), f"{saida}/gravacao.mov"], stdin=subprocess.PIPE); time.sleep(2)
    inicio = time.time()
    for i, ac in enumerate(plano["acoes"]):
        if "marca" in ac: marcas[ac["marca"]] = round(time.time() - inicio, 3)
        for k in ("clicar", "mover", "clicar_em", "mover_em"):
            if k in ac: print(ent(k, *ac[k]).strip())
        if "rolar" in ac: ent("rolar", ac["rolar"])
        if "digitar" in ac: ent("digitar", ac["digitar"])
        if "tecla" in ac: ent("tecla", ac["tecla"])
        if "respostas" in ac:
            fim = time.time() + 90
            while sum(1 for l in open(reg) if json.loads(l)["pedido"].get("tools")) < ac["respostas"] and time.time() < fim: time.sleep(0.1)
        time.sleep(ac.get("pausa", 0.5))
        if ac.get("foto"):
            subprocess.run(["screencapture", "-x", f"{saida}/{i:02}.png"]); print(i, ent('janelas') if i == 0 else '')
        if ac.get('arvore'): print(ent('arvore', ac['arvore'])[:9000])
        if app.poll() is not None: raise SystemExit("O aplicativo fechou.")
    marcas["fim"] = round(time.time() - inicio, 3)
    if video: video.wait(plano["segundos"] + 60); marcas["fim_do_video"] = round(time.time() - inicio, 3)
finally:
    json.dump(marcas, open(f"{saida}/marcas.json", "w"))
    for p in reversed(filhos): p.terminate()
