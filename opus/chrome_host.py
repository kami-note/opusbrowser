"""Embute o Google Chrome (um por perfil) na janela principal, via X11/XWayland."""
import ctypes
import os
import shutil
import signal
import subprocess
import sys
import time
from pathlib import Path

from PySide6.QtCore import QObject, QTimer, Signal, Slot
from PySide6.QtGui import QGuiApplication

from .chrome_profile import build_chrome_args, install_extension, prepare_chrome_prefs, session_current_url
from .config import CHROME_BINS, CHROMIUM_BINS, ID_RE

try:
    from Xlib import X, XK, display as xdisplay
    from Xlib.ext import xtest
except ImportError:  # sem python-xlib o modo Chrome fica indisponível
    X = XK = xdisplay = xtest = None


def _die_with_parent():
    """Roda no filho antes do exec: se o app morrer (queda, kill -9), o Linux manda SIGTERM ao Chrome."""
    try:
        ctypes.CDLL("libc.so.6", use_errno=True).prctl(1, signal.SIGTERM)   # PR_SET_PDEATHSIG = 1
    except OSError:
        pass


class ChromeHost(QObject):
    """Lança um Google Chrome por perfil e embute a janela dele na janela principal (X11/XWayland)."""
    ready = Signal(str)
    closed = Signal(str)
    failed = Signal(str, str)
    titleChanged = Signal(str, str)   # perfil, título da aba ativa do Chrome
    urlRead = Signal(str, str)        # perfil, URL da aba ativa (lida do arquivo de sessão do Chrome)

    # Atalhos que o app pode enviar ao Chrome (lista FIXA: nunca se digita texto nem se manda tecla livre).
    # São atalhos reservados do navegador: a página não os recebe nem consegue interceptá-los.
    SHORTCUTS = {
        "newtab": (("ctrl",), "t"), "close": (("ctrl",), "w"), "next": (("ctrl",), "Next"),
        "prev": (("ctrl",), "Prior"), "back": (("alt",), "Left"), "forward": (("alt",), "Right"),
        "reload": (("ctrl",), "r"), "bar": (("ctrl", "shift"), "b"),
    }

    def __init__(self, base: Path, bridge=None):
        super().__init__()
        self.base = base
        self.bridge = bridge        # TabsBridge (ponte com a extensão de abas), opcional
        self.bins = {}             # perfil -> binário usado (Chrome ou Chromium)
        self.win = None            # QQuickWindow principal
        self.d = None              # conexão Xlib (preguiçosa)
        self.procs = {}            # perfil -> Popen
        self.t0 = {}               # perfil -> instante do lançamento
        self.wins = {}             # perfil -> id da janela X do Chrome
        self.req = {}              # perfil -> (x, y, w, h, visível) pedido pelo QML
        self.applied = {}          # perfil -> último estado aplicado no X
        self.pointer_in = {}       # perfil -> ponteiro estava dentro da área?
        self.seen = {}             # perfil -> quando a janela do Chrome apareceu pela 1ª vez
        self.adopted_at = {}       # perfil -> quando adotamos a janela (para dar folga antes de mapear)
        self.shown = set()         # perfis cuja janela já apareceu ao menos uma vez
        self.retries = {}          # perfil -> quantas vezes tivemos de reembutir
        self.clips = {}            # perfil -> janela X intermediária que recorta o Chrome (esconde a barra dele)
        self.titles = {}           # perfil -> último título visto
        self.top_cut = 0           # px do topo do Chrome (abas+endereço) a esconder; 0 = mostrar tudo
        self.chrome = next((p for c in CHROME_BINS if (p := shutil.which(c))), None)
        self.chromium = next((p for c in CHROMIUM_BINS if (p := shutil.which(c))), None)
        self.binary = self.chromium or self.chrome   # para a checagem 'tem navegador?'
        self.timer = QTimer(self)
        self.timer.setInterval(250)
        self.timer.timeout.connect(self._poll)
        self.timer.start()
        self.focus_timer = QTimer(self)
        self.focus_timer.setInterval(120)
        self.focus_timer.timeout.connect(self._follow_pointer)
        self.focus_timer.start()

    # ---------- infra ----------
    def log(self, *a):
        """Registra em <config>/opusbrowser.log (sempre, arquivo pequeno) e no terminal se OPUS_DEBUG estiver ligado."""
        line = time.strftime("%H:%M:%S ") + " ".join(str(x) for x in a)
        try:
            f = self.base / "opusbrowser.log"
            if f.exists() and f.stat().st_size > 200_000:
                f.replace(self.base / "opusbrowser.log.1")
            with open(f, "a", encoding="utf-8") as fh:
                fh.write(line + "\n")
        except OSError:
            pass
        if os.environ.get("OPUS_DEBUG"):
            print("[chrome]", line, file=sys.stderr, flush=True)

    def attach(self, win):
        self.win = win
        self.log("attach win=", win, "winId=", int(win.winId()))

    def _display(self):
        if self.d is None and xdisplay is not None:
            try:
                self.d = xdisplay.Display()
            except Exception:
                self.d = None
        return self.d

    def _parent_id(self):
        return int(self.win.winId()) if self.win is not None else 0

    def _udd(self, pid):
        return self.base / "chrome" / pid

    def _pick_binary(self, udd):
        """Perfil existente continua no navegador que o criou (o login fica cifrado com a chave dele);
        perfil novo usa o Chromium, que aceita a extensão de abas. Devolve (binário, é_chromium)."""
        marker = udd / ".opus-engine"
        try:
            engine = marker.read_text("utf-8").strip()
        except OSError:
            engine = "chrome" if (udd / "Default" / "Preferences").exists() else "chromium"
        if engine == "chromium" and not self.chromium:
            engine = "chrome"
        if engine == "chrome" and not self.chrome:
            engine = "chromium"
        try:
            marker.write_text(engine, "utf-8")
        except OSError:
            pass
        return (self.chromium if engine == "chromium" else self.chrome), engine == "chromium"

    def _find_window(self, pid):
        try:
            out = subprocess.run(["xdotool", "search", "--class", f"opus{pid}"],
                                 capture_output=True, text=True, timeout=2).stdout.split()
        except (OSError, subprocess.TimeoutExpired):
            return None
        d, best, best_area = self._display(), None, 0
        for s in out:
            try:
                g = d.create_resource_object("window", int(s)).get_geometry()
            except Exception:
                continue
            if g.width > 400 and g.height > 300 and g.width * g.height > best_area:
                best, best_area = int(s), g.width * g.height
        return best

    def _forget(self, pid, terminate=True):
        proc = self.procs.pop(pid, None)
        self.bins.pop(pid, None)
        if self.bridge is not None:
            self.bridge.unregister(pid)
        self.shown.discard(pid)
        for m in (self.t0, self.wins, self.req, self.applied, self.pointer_in, self.seen, self.retries, self.adopted_at, self.titles):
            m.pop(pid, None)
        clip = self.clips.pop(pid, None)
        if clip is not None and self._display() is not None:
            try:
                self._display().create_resource_object("window", clip).destroy()
                self._display().sync()
            except Exception:
                pass
        if proc is not None and terminate and proc.poll() is None:
            proc.terminate()  # SIGTERM: o Chrome fecha com calma e guarda a sessão
            QTimer.singleShot(8000, lambda p=proc: (p.poll() is None and p.kill(), p.poll()))

    # ---------- API para o QML ----------
    @Slot(result=bool)
    def hasChrome(self):
        return bool(self.binary) and xdisplay is not None and QGuiApplication.platformName() == "xcb"

    @Slot(str, result=bool)
    def isStarted(self, pid):
        return pid in self.procs

    @Slot(str, str, str, str)
    def ensure(self, pid, url, proxy, color):
        if pid in self.procs or not ID_RE.fullmatch(pid or ""):
            return
        if not (self.chrome or self.chromium):
            self.failed.emit(pid, "Nem o Google Chrome nem o Chromium foram encontrados nesta máquina.")
            return
        if xdisplay is None or QGuiApplication.platformName() != "xcb":
            self.failed.emit(pid, "O modo Chrome precisa rodar em X11/XWayland (e do pacote python-xlib).")
            return
        udd = self._udd(pid)
        udd.mkdir(parents=True, exist_ok=True)
        binary, is_chromium = self._pick_binary(udd)   # antes de gravar as preferências (elas criam o sinal "perfil já existia")
        self.bins[pid] = binary
        try:
            prepare_chrome_prefs(udd, color, url)
        except OSError:
            pass  # sem tema integrado, mas o Chrome abre normalmente
        ext_dir = None
        if is_chromium and self.bridge is not None:
            try:
                ext_dir = install_extension(udd, self.bridge.port, self.bridge.register(pid), pid)
            except OSError:
                ext_dir = None   # sem a extensão o Chromium abre igual (os botões usam atalhos de teclado)
        try:
            args = build_chrome_args(binary, udd, pid, url, proxy, ext_dir)
        except ValueError as e:
            self.failed.emit(pid, str(e))
            return
        try:
            self.procs[pid] = subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                          preexec_fn=_die_with_parent)
        except OSError as e:
            self.failed.emit(pid, f"Não foi possível iniciar o Chrome: {e}")
            return
        self.t0[pid] = time.time()
        self.log("lançou", pid, os.path.basename(binary), "extensão" if ext_dir else "sem extensão")

    @Slot(str)
    def newTab(self, pid):
        """Nova aba DENTRO do Chrome do perfil (o Chrome encaminha para a instância que já está aberta)."""
        if pid in self.procs and self.bins.get(pid):
            subprocess.Popen([self.bins[pid], f"--user-data-dir={self._udd(pid)}", "chrome://newtab"],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    @Slot(str, str)
    def openUrl(self, pid, url):
        """Abre um endereço numa aba nova do Chrome do perfil (o Chrome encaminha à instância aberta)."""
        if pid in self.procs and self.bins.get(pid) and url.startswith(("http://", "https://")):
            subprocess.Popen([self.bins[pid], f"--user-data-dir={self._udd(pid)}", url],
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    @Slot(int)
    def setTopCut(self, px):
        """Quantos pixels do topo do Chrome (abas + endereço) ficam escondidos. 0 = mostra a barra dele."""
        self.top_cut = max(0, min(int(px), 400))

    @Slot(str, str)
    def shortcut(self, pid, name):
        """Envia ao Chrome do perfil um atalho da lista fixa SHORTCUTS (como se você apertasse a tecla)."""
        spec = self.SHORTCUTS.get(name)
        d = self._display()
        if spec is None or d is None or pid not in self.wins or xtest is None:
            return
        mods, key = spec
        try:
            win = d.create_resource_object("window", self.wins[pid])
            win.set_input_focus(X.RevertToParent, X.CurrentTime)
            d.sync()
            names = {"ctrl": "Control_L", "alt": "Alt_L", "shift": "Shift_L"}
            codes = [d.keysym_to_keycode(XK.string_to_keysym(names[k])) for k in mods]
            kc = d.keysym_to_keycode(XK.string_to_keysym(key))
            if not kc or not all(codes):
                return
            for c in codes:
                xtest.fake_input(d, X.KeyPress, c)
            xtest.fake_input(d, X.KeyPress, kc)
            xtest.fake_input(d, X.KeyRelease, kc)
            for c in reversed(codes):
                xtest.fake_input(d, X.KeyRelease, c)
            d.sync()
        except Exception as e:
            self.log("atalho falhou", name, e)

    @Slot(str)
    def readUrl(self, pid):
        """URL da aba ativa do Chrome, lida do arquivo de sessão que ele grava (pode atrasar uns 3 s).
        Sem teclado e sem área de transferência. Avisa por urlRead; se não souber, não avisa."""
        url = session_current_url(self._udd(pid))
        if url:
            self.urlRead.emit(pid, url)

    @Slot(str, int, int, int, int, bool)
    def place(self, pid, x, y, w, h, visible):
        if pid not in self.procs or w <= 0 or h <= 0:
            return
        self.req[pid] = (x, y, w, h, visible, self.top_cut)
        if pid in self.wins:
            self._apply(pid)

    @Slot(str)
    def stop(self, pid):
        if pid in self.procs:
            self._forget(pid)

    @Slot()
    def stopAll(self):
        """Fecha todos os Chromes e ESPERA terminarem (o app está saindo; não dá para adiar o kill)."""
        procs = [p for p in self.procs.values()]
        for pid in list(self.procs):
            self._forget(pid, terminate=False)
        for p in procs:
            if p.poll() is None:
                p.terminate()        # SIGTERM: o Chrome guarda a sessão e sai
        deadline = time.time() + 6
        for p in procs:
            try:
                p.wait(timeout=max(0.1, deadline - time.time()))
            except subprocess.TimeoutExpired:
                p.kill()
                p.wait()

    # ---------- X11 ----------
    def _apply(self, pid):
        st = self.req.get(pid)
        if st is None or self.applied.get(pid) == st:
            return
        d = self._display()
        if d is None:
            return
        x, y, w, h, vis, cut = st
        try:
            win = d.create_resource_object("window", self.wins[pid])
            clip = d.create_resource_object("window", self.clips[pid])
            clip.configure(x=x, y=y, width=w, height=h)                       # a moldura visível
            win.configure(x=0, y=-cut, width=w, height=h + cut, border_width=0)  # o Chrome, com o topo para fora dela
            if vis:
                if time.time() - self.adopted_at.get(pid, 0) < 1.2:
                    d.sync()
                    return  # folga: o gerenciador ainda "lembra" da janela; tentamos de novo no próximo ciclo
                clip.map()
                win.map()
                if not (self.applied.get(pid) or (0, 0, 0, 0, False, 0))[4]:
                    win.set_input_focus(X.RevertToParent, X.CurrentTime)  # voltou a aparecer: teclado vai pro Chrome
                if pid not in self.shown:
                    self.shown.add(pid)
                    self.ready.emit(pid)
            else:
                clip.unmap()
                win.unmap()
            d.sync()
            self.applied[pid] = st
        except Exception:
            pass

    def _wm_settled(self, wid, since):
        """True quando o gerenciador de janelas já adotou a janela (mapeada e dentro de uma moldura)."""
        if since >= 4:   # sem gerenciador (ou sem moldura): não esperamos para sempre
            return True
        try:
            w = self._display().create_resource_object("window", wid)
            viewable = w.get_attributes().map_state == X.IsViewable
            framed = w.query_tree().parent.id != self._display().screen().root.id
            return viewable and framed and since >= 1.0
        except Exception:
            return False

    def _adopt(self, pid, win, parent, x, y):
        """Tira a janela das mãos do gerenciador de janelas e a põe dentro da nossa.
        Medido: sempre adotar ESCONDIDA (desmapeada) e só mapear depois de uma folga. Mapear junto com
        o reparentar faz o gerenciador recolher a janela de volta para uma moldura dele."""
        d = self._display()
        win.unmap()
        d.sync()
        win.reparent(parent, 0, 0)
        d.sync()
        self.adopted_at[pid] = time.time()
        self.applied.pop(pid, None)

    def _embed(self, pid, wid):
        d = self._display()
        parent = self._parent_id()
        if d is None or not parent:
            self.log("embed abortado: display=", d, "parent=", parent)
            return
        x, y, w, h, vis, cut = self.req.setdefault(pid, (0, 0, 800, 600, False, self.top_cut))
        self.log("embutindo", pid, "wid=", wid, "pai=", parent, "req=", (x, y, w, h, vis, cut))
        try:
            win = d.create_resource_object("window", wid)
            if pid not in self.clips:   # janela que recorta o Chrome: filha da nossa, do tamanho da área visível
                top = d.create_resource_object("window", parent)
                clip = top.create_window(x, y, max(w, 1), max(h, 1), 0, X.CopyFromParent, X.InputOutput, X.CopyFromParent,
                                         background_pixel=0xFFFFFFFF)
                self.clips[pid] = clip.id
            self._adopt(pid, win, self.clips[pid], 0, 0)
        except Exception as e:
            self.log("falha ao embutir:", pid, repr(e))
            self.failed.emit(pid, f"Não foi possível embutir a janela do Chrome: {e}")
            self._forget(pid)
            return
        self.wins[pid] = wid
        self._apply(pid)

    def _poll(self):
        for pid in list(self.procs):
            proc = self.procs.get(pid)
            if proc is None:
                continue
            wid = self.wins.get(pid)
            age = time.time() - self.t0.get(pid, time.time())
            if wid is None:
                found = self._find_window(pid)
                self.log("procurando", pid, "achou=", found, "idade=", round(age, 1), "proc_vivo=", proc.poll() is None)
                if found:
                    first = self.seen.setdefault(pid, time.time())
                    if self._wm_settled(found, time.time() - first):
                        self._embed(pid, found)
                elif proc.poll() is not None and age > 2.5:
                    code = proc.poll()
                    self.log("o navegador fechou sozinho sem abrir janela: perfil", pid, "código", code, "binário", self.bins.get(pid))
                    self.failed.emit(pid, f"O navegador fechou logo depois de abrir (código {code}). "
                                          f"Se o perfil estiver aberto em outro lugar, feche-o. Detalhes: {self.base / 'opusbrowser.log'}")
                    self._forget(pid)
                elif age > 45:
                    self.log("sem janela depois de 45 s: perfil", pid)
                    self.failed.emit(pid, f"O navegador não abriu a janela a tempo. Detalhes: {self.base / 'opusbrowser.log'}")
                    self._forget(pid)
                continue
            try:  # a janela ainda existe? (o usuário pode ter fechado o Chrome)
                w = self._display().create_resource_object("window", wid)
                w.get_geometry()
                if w.query_tree().parent.id != self.clips.get(pid):
                    # o gerenciador de janelas puxou a janela de volta: embute de novo
                    n = self.retries[pid] = self.retries.get(pid, 0) + 1
                    self.log("reembutindo", pid, "tentativa", n, "pai_atual=", w.query_tree().parent.id, "clip=", self.clips.get(pid))
                    if n <= 40:
                        self.applied.pop(pid, None)
                        self._adopt(pid, w, self.clips[pid], 0, 0)
                title = self._window_title(w)
                if title is not None and title != self.titles.get(pid):
                    self.titles[pid] = title
                    self.titleChanged.emit(pid, title)
            except Exception:
                self.log("a janela do navegador sumiu: perfil", pid, "processo ainda vivo:", proc.poll() is None, "código:", proc.poll())
                self._forget(pid, terminate=False)
                self.closed.emit(pid)

    def _window_title(self, w):
        """Título da aba ativa (o Chrome o publica como nome da janela), sem o sufixo ' - Google Chrome'."""
        try:
            d = self._display()
            prop = w.get_full_property(d.intern_atom("_NET_WM_NAME"), d.intern_atom("UTF8_STRING"))
            t = prop.value.decode("utf-8", "replace") if prop is not None else (w.get_wm_name() or "")
        except Exception:
            return None
        for suffix in (" - Google Chrome", " - Chromium"):
            if t.endswith(suffix):
                t = t[: -len(suffix)]
        return t

    def _follow_pointer(self):
        """Quando o mouse ENTRA na área do Chrome, o teclado passa para ele."""
        d = self._display()
        if d is None:
            return
        for pid, st in list(self.applied.items()):
            if not st[4] or pid not in self.wins:
                self.pointer_in[pid] = False
                continue
            try:
                root = d.screen().root
                p = root.query_pointer()
                win = d.create_resource_object("window", self.wins[pid])
                clipw = d.create_resource_object("window", self.clips[pid])
                o = clipw.translate_coords(root, 0, 0)
                g = clipw.get_geometry()
                inside = (-o.x <= p.root_x < -o.x + g.width) and (-o.y <= p.root_y < -o.y + g.height)
                if inside and not self.pointer_in.get(pid):
                    win.set_input_focus(X.RevertToParent, X.CurrentTime)
                    d.sync()
                self.pointer_in[pid] = inside
            except Exception:
                pass
