"""Gera os prints do README com perfis FICTÍCIOS, numa pasta temporária (não toca nos seus dados).
Uso: QT_QPA_PLATFORM=offscreen .venv/bin/python tools/capturar_telas.py docs/img"""
import json, os, sys, tempfile, threading, time
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

tmp = Path(tempfile.mkdtemp(prefix="opus-demo-"))
for v in ("CONFIG", "DATA", "CACHE"):
    os.environ[f"XDG_{v}_HOME"] = str(tmp / v.lower())
out = Path(sys.argv[1]).resolve(); out.mkdir(parents=True, exist_ok=True)
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from PySide6.QtCore import QMetaObject, QObject, Q_ARG, QTimer, QUrl, Qt
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtQuickControls2 import QQuickStyle
from PySide6.QtWebEngineQuick import QtWebEngineQuick
from opus.backend import Backend
from opus.chrome_host import ChromeHost
from opus.tabs_bridge import TabsBridge

PAGE = """<html><head><meta charset="utf-8"><title>Café Brisa</title></head><body style="margin:0;font-family:sans-serif;background:#f6f7f9;color:#1f2329">
<div style="max-width:640px;margin:90px auto;text-align:center"><h1 style="font-size:40px">Café Brisa</h1>
<p style="color:#8b9099;font-size:18px">Página de demonstração do OpusBrowser</p>
<div style="display:flex;gap:16px;justify-content:center;margin-top:40px">
<div style="padding:28px 36px;background:#fff;border:1px solid #e9ebef;border-radius:14px">Cardápio</div>
<div style="padding:28px 36px;background:#fff;border:1px solid #e9ebef;border-radius:14px">Promoções</div>
<div style="padding:28px 36px;background:#fff;border:1px solid #e9ebef;border-radius:14px">Contato</div></div></div></body></html>"""
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200); self.send_header("Content-Type", "text/html; charset=utf-8"); self.end_headers()
        self.wfile.write(PAGE.encode())
    def log_message(self, *a): pass
srv = HTTPServer(("127.0.0.1", 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
HOME = f"http://127.0.0.1:{srv.server_port}/"

now = int(time.time() * 1000)
def P(i, n, cor, desc, pasta, tags, eng, dias):
    return dict(id=i, name=n, color=cor, home=HOME, description=desc, folder=pasta, tags=tags,
                created=now - dias * 86400000, lastOpened=now - dias * 3600000, engine=eng, proxy="")
demo = {"profiles": [
    P("cafebrisa", "Café Brisa", "#f59e0b", "Perfil da cafeteria", "Clientes", "cafeteria,loja", "leve", 1),
    P("studiolume", "Studio Lume", "#8b5cf6", "Estúdio de fotografia", "Clientes", "foto", "chrome", 2),
    P("lojaaurora", "Loja Aurora", "#e5484d", "Loja de roupas", "Clientes", "moda,loja", "chrome", 3),
    P("petfeliz", "Pet Feliz", "#16a34a", "Pet shop do bairro", "Clientes", "pet", "leve", 4),
    P("marcaprop", "Marca própria", "#1a7cf0", "Conta da minha marca", "Minhas contas", "marca", "chrome", 5),
    P("blogviagem", "Blog de Viagem", "#06b6d4", "Roteiros e dicas", "Minhas contas", "blog", "leve", 6),
    P("testes", "Conta de testes", "#64748b", "Para experimentar", "", "teste", "leve", 7)],
    "folders": ["Clientes", "Minhas contas"], "pendingWipe": [], "session": [], "current": -1}

QQuickStyle.setStyle("Basic")
QtWebEngineQuick.initialize()
app = QGuiApplication(sys.argv)
app.setApplicationName("OpusBrowser"); app.setOrganizationName("OpusBrowser")
backend = Backend(); backend.file.write_text(json.dumps(demo), "utf-8")
bridge = TabsBridge(); host = ChromeHost(backend.dir, bridge)
engine = QQmlApplicationEngine()
for n, o in (("backend", backend), ("chromeHost", host), ("tabsBridge", bridge)):
    engine.rootContext().setContextProperty(n, o)
engine.load(QUrl.fromLocalFile(str(Path(__file__).resolve().parent.parent / "Main.qml")))
win = engine.rootObjects()[0]
win.resize(1360, 820)

def call(obj, fn, *args):
    QMetaObject.invokeMethod(obj, fn, Qt.DirectConnection, *[Q_ARG("QVariant", a) for a in args])
def close(name):
    m = win.findChild(QObject, name)
    if m: QMetaObject.invokeMethod(m, "close", Qt.DirectConnection)
def abre(name, x, y):
    m = win.findChild(QObject, name)
    m.setProperty("x", x); m.setProperty("y", y)
    QMetaObject.invokeMethod(m, "open", Qt.DirectConnection)
def snap(nome):
    win.grabWindow().save(str(out / f"{nome}.png")); print("ok", nome, flush=True)

steps = [
    (1500, lambda: snap("perfis")),
    (300,  lambda: (call(win, "showRowMenu", "lojaaurora", "Loja Aurora"), close("rowMenu"), abre("rowMenu", 600, 300))),
    (700,  lambda: (snap("menu-perfil"), close("rowMenu"))),
    (300,  lambda: call(win, "startProfile", "cafebrisa")),
    (3500, lambda: snap("navegador")),
    (300,  lambda: (call(win, "showTabMenu", 0), close("tabMenu"), abre("tabMenu", 150, 40))),
    (700,  lambda: (snap("menu-aba"), close("tabMenu"))),
    (200,  lambda: app.quit()),
]
t = 0
for delay, fn in steps:
    t += delay; QTimer.singleShot(t, fn)
app.exec()
