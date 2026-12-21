"""Ponte entre a extensão 'OpusBrowser Abas' (dentro do Chromium) e o app, por WebSocket em 127.0.0.1.
Cada perfil recebe um token aleatório; quem não souber o token (uma página web, por exemplo) é recusado."""
import hmac
import json
import secrets

from PySide6.QtCore import QObject, QUrlQuery, Signal, Slot
from PySide6.QtNetwork import QHostAddress
from PySide6.QtWebSockets import QWebSocketServer

from .config import ID_RE

MAX_MSG = 256 * 1024
ACTIONS = ("activate", "new", "close", "back", "forward", "reload", "navigate")


def valid_web_url(u):
    return isinstance(u, str) and u.startswith(("http://", "https://")) and "\n" not in u and len(u) < 4000


def build_command(name, tab_id=0, url=""):
    """Comando para a extensão (dict) ou None se inválido. Função pura, testada."""
    if name not in ACTIONS:
        return None
    msg = {"cmd": name}
    if name in ("activate", "close", "back", "forward", "reload", "navigate"):
        if not isinstance(tab_id, int) or tab_id < 0:
            return None
        msg["id"] = tab_id
    if name in ("new", "navigate"):
        if name == "navigate" and not valid_web_url(url):
            return None
        if name == "new" and url and not valid_web_url(url):
            return None
        msg["url"] = url
    return msg


class TabsBridge(QObject):
    tabsChanged = Signal(str, str)        # perfil, JSON com a lista de abas do Chromium
    connectedChanged = Signal(str, bool)  # perfil, extensão conectada?

    def __init__(self):
        super().__init__()
        self.tokens = {}    # perfil -> token
        self.socks = {}     # perfil -> QWebSocket
        self.server = QWebSocketServer("opusbrowser", QWebSocketServer.SslMode.NonSecureMode, self)
        self.server.listen(QHostAddress.SpecialAddress.LocalHost, 0)
        self.server.newConnection.connect(self._on_connection)

    @property
    def port(self):
        return self.server.serverPort()

    def register(self, pid):
        """Gera o token do perfil (a extensão recebe junto com a porta)."""
        tok = secrets.token_hex(16)
        self.tokens[pid] = tok
        return tok

    def unregister(self, pid):
        self.tokens.pop(pid, None)
        s = self.socks.pop(pid, None)
        if s is not None:
            s.close()

    def _on_connection(self):
        sock = self.server.nextPendingConnection()
        q = QUrlQuery(sock.requestUrl())
        pid, tok = q.queryItemValue("pid"), q.queryItemValue("token")
        origin = sock.origin() or ""
        expected = self.tokens.get(pid)
        # só a extensão (origem chrome-extension://) com o token certo; páginas web são recusadas
        if not ID_RE.fullmatch(pid) or expected is None or not hmac.compare_digest(tok, expected) \
                or (origin and not origin.startswith("chrome-extension://")):
            sock.close()
            return
        old = self.socks.get(pid)
        self.socks[pid] = sock
        if old is not None and old is not sock:
            old.close()
        sock.setReadBufferSize(MAX_MSG)
        sock.textMessageReceived.connect(lambda text, p=pid: self._on_text(p, text))
        sock.disconnected.connect(lambda p=pid, s=sock: self._on_gone(p, s))
        self.connectedChanged.emit(pid, True)

    def _on_gone(self, pid, sock):
        if self.socks.get(pid) is sock:
            self.socks.pop(pid, None)
            self.connectedChanged.emit(pid, False)

    def _on_text(self, pid, text):
        if len(text) > MAX_MSG:
            return
        try:
            msg = json.loads(text)
        except ValueError:
            return
        if isinstance(msg, dict) and msg.get("type") == "tabs" and isinstance(msg.get("tabs"), list):
            self.tabsChanged.emit(pid, json.dumps(msg["tabs"]))

    # ---- API para o QML ----
    @Slot(str, str, int, str)
    def action(self, pid, name, tab_id, url):
        sock = self.socks.get(pid)
        cmd = build_command(name, tab_id, url)
        if sock is not None and cmd is not None:
            sock.sendTextMessage(json.dumps(cmd))
