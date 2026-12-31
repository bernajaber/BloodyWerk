#!/usr/bin/env python3
"""Modelo de teste: fala o protocolo "chat completions" e devolve respostas roteirizadas.

Só o texto e o pedido de comando saem daqui. Quem executa o comando, aplica as
permissões e desenha a tela é o aplicativo. O roteiro reage ao resultado real:
"se_recusado" só é usado quando o aplicativo recusou o comando de verdade.

Uso: modelo_de_teste.py ROTEIRO.json PORTA REGISTRO.jsonl
"""
import json
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

roteiro = json.load(open(sys.argv[1], encoding="utf-8"))
registro = open(sys.argv[3], "a", encoding="utf-8")
trava = threading.Lock()


def texto_de(mensagem):
    c = mensagem.get("content") or ""
    if isinstance(c, str):
        return c
    return "\n".join(p.get("text", "") for p in c if isinstance(p, dict))


def recusado(resultado, passo):
    """Todo comando que rodou termina com a linha do código de saída. As outras ferramentas dizem que foram negadas."""
    if "ferramenta" in passo:
        return any(p in resultado.lower() for p in ("declined", "denied", "rejected", "refused"))
    return "[exit code" not in resultado


def proximo_passo(mensagens):
    ultimo = max((i for i, m in enumerate(mensagens) if m["role"] == "user"), default=-1)
    pedido = texto_de(mensagens[ultimo]) if ultimo >= 0 else ""
    turno = next((t for t in roteiro["turnos"] if t["quando"] in pedido), None)
    if turno is None:
        return {"texto": roteiro.get("padrao", "Pronto.")}
    resultados = [texto_de(m) for m in mensagens[ultimo + 1:] if m["role"] == "tool"]
    passos = list(turno["passos"])
    for r in resultados:
        atual = passos.pop(0)
        if recusado(r, atual) and "se_recusado" in atual:
            passos = list(atual["se_recusado"])
    return passos[0]


class Servidor(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def do_GET(self):
        self.json({"object": "list", "data": [{"id": roteiro["modelo"], "object": "model"}]})

    def json(self, valor):
        corpo = json.dumps(valor).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(corpo)))
        self.end_headers()
        self.wfile.write(corpo)

    def do_POST(self):
        pedido = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        # Pedidos sem ferramentas são auxiliares, como dar título à conversa.
        passo = proximo_passo(pedido["messages"]) if pedido.get("tools") else {"texto": roteiro["titulo"]}
        with trava:
            registro.write(json.dumps({"t": time.time(), "passo": passo, "pedido": pedido}, ensure_ascii=False) + "\n")
            registro.flush()
        if not pedido.get("stream"):
            msg = {"role": "assistant", "content": passo.get("texto", "")}
            if "comando" in passo or "ferramenta" in passo:
                msg["tool_calls"] = [self.chamada(passo)]
            self.json({"id": "t", "object": "chat.completion", "model": roteiro["modelo"], "choices": [
                {"index": 0, "message": msg, "finish_reason": "tool_calls" if "comando" in passo or "ferramenta" in passo else "stop"}],
                "usage": self.uso()})
            return
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Connection", "close")
        self.end_headers()
        if pedido.get("tools"):
            time.sleep(passo.get("espera", 0.8))
        for palavra in passo.get("texto", "").split(" "):
            if palavra:
                self.evento({"content": palavra + " "})
                time.sleep(0.03)
        if "comando" in passo or "ferramenta" in passo:
            self.evento({"tool_calls": [{"index": 0, **self.chamada(passo)}]})
        self.evento({}, "tool_calls" if "comando" in passo or "ferramenta" in passo else "stop")
        self.wfile.write(b"data: [DONE]\n\n")
        self.close_connection = True

    @staticmethod
    def uso():
        return {"prompt_tokens": 100, "completion_tokens": 20, "total_tokens": 120}

    @staticmethod
    def chamada(passo):
        if "ferramenta" in passo:
            return {"id": "call_%d" % time.time_ns(), "type": "function", "function": {
                "name": passo["ferramenta"], "arguments": json.dumps(passo["dados"], ensure_ascii=False)}}
        args = {"command": passo["comando"]}
        if "descricao" in passo:
            args["description"] = passo["descricao"]
        return {"id": "call_%d" % time.time_ns(), "type": "function",
                "function": {"name": "run_command", "arguments": json.dumps(args, ensure_ascii=False)}}

    def evento(self, delta, fim=None):
        dado = {"id": "t", "object": "chat.completion.chunk", "model": roteiro["modelo"],
                "choices": [{"index": 0, "delta": {"role": "assistant", **delta}, "finish_reason": fim}]}
        if fim:
            dado["usage"] = self.uso()
        self.wfile.write(b"data: " + json.dumps(dado, ensure_ascii=False).encode() + b"\n\n")
        self.wfile.flush()


ThreadingHTTPServer(("127.0.0.1", int(sys.argv[2])), Servidor).serve_forever()
