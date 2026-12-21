"""Preparo do Chrome de um perfil: argumentos de linha de comando, preferências e leitura de sessão.
Sem dependência de Qt/X11, então dá para testar isoladamente."""
import json
import os
import re
import shutil
import struct
from pathlib import Path

from .config import PROXY_RE


def _argb(color):
    """'#rrggbb' -> inteiro ARGB com sinal de 32 bits (formato que o Chrome grava nas preferências)."""
    c = (color or "").lstrip("#")
    if not re.fullmatch(r"[0-9a-fA-F]{6}", c):
        c = "1a7cf0"
    v = 0xFF000000 | int(c, 16)
    return v - (1 << 32) if v >= (1 << 31) else v


def session_has_url(udd, url):
    """True se a última sessão salva do Chrome já contém essa página (evita duplicar a aba inicial).
    As URLs ficam em texto puro no arquivo Session_* (formato SNSS); basta procurar os bytes."""
    try:
        files = sorted((Path(udd) / "Default" / "Sessions").glob("Session_*"), key=lambda f: f.stat().st_mtime)
        if not files:
            return False
        return url.rstrip("/").encode() in files[-1].read_bytes()
    except OSError:
        return False


EXT_SRC = Path(__file__).parent / "extension"


def install_extension(udd, port, token, pid):
    """Copia a extensão 'OpusBrowser Abas' para a pasta do perfil e grava a porta/token dela. Devolve a pasta."""
    dest = Path(udd) / "opus-ext"
    dest.mkdir(parents=True, exist_ok=True)
    for name in ("manifest.json", "background.js"):
        shutil.copyfile(EXT_SRC / name, dest / name)
    cfg = dest / "config.json"
    tmp = cfg.with_suffix(".tmp")
    tmp.write_text(json.dumps({"port": port, "token": token, "pid": pid}), "utf-8")
    os.replace(tmp, cfg)
    return dest


def build_chrome_args(binary, udd, pid, home, proxy="", extension_dir=None):
    """Argumentos de linha de comando do Chrome de um perfil (função pura, testável).
    Levanta ValueError se o proxy for inválido."""
    args = [binary, f"--user-data-dir={udd}", "--ozone-platform=x11", f"--class=opus{pid}",
            "--no-first-run", "--no-default-browser-check"]
    if proxy:
        if not PROXY_RE.fullmatch(proxy):
            raise ValueError("Proxy inválido. Use http://host:porta ou socks5://host:porta")
        args.append(f"--proxy-server={proxy}")
    if extension_dir:
        args.append(f"--load-extension={extension_dir}")
    if home and home.startswith(("http://", "https://")) and not session_has_url(udd, home):
        args.append(home)   # aba nova junto com as restauradas, só se ainda não estiver entre elas
    return args


def prepare_chrome_prefs(udd, color, home=""):
    """Integra o Chrome ao app: sem moldura própria (sem cantos/sombra/botão de fechar), tema claro
    e cor de destaque igual à do perfil. Só escreve com o Chrome fechado, para ele não sobrescrever."""
    pdir = udd / "Default"
    pdir.mkdir(parents=True, exist_ok=True)
    path = pdir / "Preferences"
    try:
        data = json.loads(path.read_text("utf-8"))
        if not isinstance(data, dict):
            data = {}
    except (OSError, ValueError):
        data = {}
    browser = data.setdefault("browser", {})
    browser["custom_chrome_frame"] = False          # "Usar barra de título e bordas do sistema"
    data.setdefault("extensions", {}).setdefault("theme", {})["system_theme"] = 0   # tema clássico (não o GTK escuro do sistema)
    theme = browser.setdefault("theme", {})
    theme["color_scheme2"] = 1                       # 1 = claro
    theme["user_color2"] = _argb(color)              # cor do perfil
    theme["color_variant2"] = 1                      # tonal spot
    # Ao iniciar: restaura as abas da última vez. A página inicial entra como aba EXTRA (argumento de linha de comando).
    session = data.setdefault("session", {})
    session["restore_on_startup"] = 1
    session.pop("startup_urls", None)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data), "utf-8")
    os.replace(tmp, path)


# Comandos do arquivo de sessão do Chrome (formato SNSS) que interessam para achar a aba ativa.
_CMD_TAB_INDEX = 2        # (tab_id, índice da aba na janela)
_CMD_NAV = 6              # (tab_id, índice da navegação, url, ...)
_CMD_SEL_NAV = 7          # (tab_id, índice da navegação selecionada)
_CMD_SEL_TAB = 8          # (id da janela, índice da aba selecionada)
_CMD_TAB_CLOSED = 16      # (tab_id, ...)


def parse_session_current_url(data):
    """URL da aba ativa a partir dos bytes de um arquivo Session_* do Chrome, ou "" se não der para saber.
    Lê só os 5 comandos acima; qualquer coisa estranha devolve "" (nunca levanta)."""
    try:
        if data[:4] != b"SNSS":
            return ""
        tab_pos, closed, navs, sel_nav, sel_tab = {}, set(), {}, {}, None
        pos = 8
        while pos + 3 <= len(data):
            size = struct.unpack_from("<H", data, pos)[0]
            if size == 0 or pos + 2 + size > len(data):
                break
            cid, pl = data[pos + 2], data[pos + 3: pos + 2 + size]
            pos += 2 + size
            if cid == _CMD_TAB_INDEX and len(pl) >= 8:
                tab, idx = struct.unpack_from("<ii", pl, 0)
                tab_pos[tab] = idx
            elif cid == _CMD_NAV and len(pl) >= 16:
                _, tab, idx, ulen = struct.unpack_from("<IiiI", pl, 0)
                navs.setdefault(tab, {})[idx] = pl[16:16 + ulen].decode("utf-8", "replace")
            elif cid == _CMD_SEL_NAV and len(pl) >= 8:
                tab, idx = struct.unpack_from("<ii", pl, 0)
                sel_nav[tab] = idx
            elif cid == _CMD_SEL_TAB and len(pl) >= 8:
                sel_tab = struct.unpack_from("<ii", pl, 0)[1]
            elif cid == _CMD_TAB_CLOSED and len(pl) >= 4:
                closed.add(struct.unpack_from("<i", pl, 0)[0])
        live = {t: i for t, i in tab_pos.items() if t not in closed}
        tab = next((t for t, i in live.items() if i == sel_tab), None)
        if tab is None and len(live) == 1:
            tab = next(iter(live))
        return navs.get(tab, {}).get(sel_nav.get(tab, -1), "") if tab is not None else ""
    except (struct.error, ValueError, IndexError):
        return ""


def session_current_url(udd):
    """URL da aba ativa do Chrome do perfil, lida do disco (pode estar alguns segundos atrasada)."""
    try:
        files = sorted((Path(udd) / "Default" / "Sessions").glob("Session_*"), key=lambda f: f.stat().st_mtime)
        return parse_session_current_url(files[-1].read_bytes()) if files else ""
    except OSError:
        return ""
