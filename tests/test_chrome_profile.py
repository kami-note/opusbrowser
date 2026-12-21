"""Testes da lógica pura do Chrome por perfil. Rodar: .venv/bin/python -m unittest discover -s tests"""
import json
import struct
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from opus.chrome_profile import (_argb, build_chrome_args, parse_session_current_url,  # noqa: E402
                                 install_extension, prepare_chrome_prefs, session_current_url, session_has_url)
from opus.tabs_bridge import build_command, valid_web_url  # noqa: E402


class Argb(unittest.TestCase):
    def test_azul_vira_inteiro_com_sinal(self):
        self.assertEqual(_argb("#1a7cf0"), 0xFF1A7CF0 - (1 << 32))

    def test_cor_invalida_cai_no_padrao(self):
        self.assertEqual(_argb("azul"), _argb("#1a7cf0"))
        self.assertEqual(_argb(None), _argb("#1a7cf0"))


class Prefs(unittest.TestCase):
    def test_grava_tema_e_restaura_sessao(self):
        with tempfile.TemporaryDirectory() as d:
            prepare_chrome_prefs(Path(d), "#112233")
            p = json.loads((Path(d) / "Default" / "Preferences").read_text())
            self.assertFalse(p["browser"]["custom_chrome_frame"])
            self.assertEqual(p["session"]["restore_on_startup"], 1)
            self.assertNotIn("startup_urls", p["session"])

    def test_preserva_preferencias_existentes_e_remove_startup_urls(self):
        with tempfile.TemporaryDirectory() as d:
            pf = Path(d) / "Default" / "Preferences"
            pf.parent.mkdir(parents=True)
            pf.write_text(json.dumps({"x": 1, "session": {"restore_on_startup": 4, "startup_urls": ["a"]}}))
            prepare_chrome_prefs(Path(d), "#112233")
            p = json.loads(pf.read_text())
            self.assertEqual(p["x"], 1)
            self.assertEqual(p["session"], {"restore_on_startup": 1})

    def test_preferencias_corrompidas_nao_quebram(self):
        with tempfile.TemporaryDirectory() as d:
            pf = Path(d) / "Default" / "Preferences"
            pf.parent.mkdir(parents=True)
            pf.write_text("{lixo")
            prepare_chrome_prefs(Path(d), "#112233")
            self.assertIn("browser", json.loads(pf.read_text()))


class Args(unittest.TestCase):
    def test_primeira_vez_abre_a_pagina_inicial(self):
        with tempfile.TemporaryDirectory() as d:
            a = build_chrome_args("chrome", Path(d), "p1", "https://www.instagram.com/")
            self.assertEqual(a[-1], "https://www.instagram.com/")
            self.assertIn("--class=opusp1", a)

    def test_nao_duplica_pagina_ja_restaurada(self):
        with tempfile.TemporaryDirectory() as d:
            s = Path(d) / "Default" / "Sessions"
            s.mkdir(parents=True)
            (s / "Session_1").write_bytes(b"SNSS\x03\x00\x00\x00...https://www.instagram.com/...")
            self.assertTrue(session_has_url(Path(d), "https://www.instagram.com/"))
            a = build_chrome_args("chrome", Path(d), "p1", "https://www.instagram.com/")
            self.assertNotIn("https://www.instagram.com/", a)

    def test_pagina_diferente_ainda_abre(self):
        with tempfile.TemporaryDirectory() as d:
            s = Path(d) / "Default" / "Sessions"
            s.mkdir(parents=True)
            (s / "Session_1").write_bytes(b"https://example.com/")
            a = build_chrome_args("chrome", Path(d), "p1", "https://www.instagram.com/")
            self.assertEqual(a[-1], "https://www.instagram.com/")

    def test_proxy_valido_e_invalido(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertIn("--proxy-server=socks5://127.0.0.1:9050",
                          build_chrome_args("chrome", Path(d), "p1", "", "socks5://127.0.0.1:9050"))
            for ruim in ("127.0.0.1:80", "http://x y:80", "http://h:80 --no-sandbox", "file:///etc"):
                with self.assertRaises(ValueError):
                    build_chrome_args("chrome", Path(d), "p1", "", ruim)

    def test_home_que_nao_e_http_e_ignorada(self):
        with tempfile.TemporaryDirectory() as d:
            for h in ("", "file:///etc/passwd", "--no-sandbox", "javascript:alert(1)"):
                a = build_chrome_args("chrome", Path(d), "p1", h)
                self.assertEqual(a[-1], "--no-default-browser-check")


def _cmd(cid, payload):
    return struct.pack("<H", len(payload) + 1) + bytes([cid]) + payload


def _nav(tab, idx, url):
    u = url.encode()
    return _cmd(6, struct.pack("<IiiI", 12 + len(u), tab, idx, len(u)) + u)


def _snss(*cmds):
    return b"SNSS" + struct.pack("<i", 3) + b"".join(cmds)


class SessionUrl(unittest.TestCase):
    def test_aba_selecionada_entre_varias(self):
        d = _snss(_cmd(2, struct.pack("<ii", 10, 0)), _nav(10, 0, "https://a.com/"), _cmd(7, struct.pack("<ii", 10, 0)),
                  _cmd(2, struct.pack("<ii", 11, 1)), _nav(11, 0, "https://b.com/"), _cmd(7, struct.pack("<ii", 11, 0)),
                  _cmd(8, struct.pack("<ii", 1, 1)))
        self.assertEqual(parse_session_current_url(d), "https://b.com/")
        d2 = d[:-3 - 8] + _cmd(8, struct.pack("<ii", 1, 0))
        self.assertEqual(parse_session_current_url(d2), "https://a.com/")

    def test_navegacao_selecionada_dentro_da_aba(self):
        d = _snss(_cmd(2, struct.pack("<ii", 5, 0)), _nav(5, 0, "https://x.com/1"), _nav(5, 1, "https://x.com/2"),
                  _cmd(7, struct.pack("<ii", 5, 1)), _cmd(8, struct.pack("<ii", 1, 0)))
        self.assertEqual(parse_session_current_url(d), "https://x.com/2")

    def test_aba_fechada_e_ignorada(self):
        d = _snss(_cmd(2, struct.pack("<ii", 10, 0)), _nav(10, 0, "https://a.com/"), _cmd(7, struct.pack("<ii", 10, 0)),
                  _cmd(2, struct.pack("<ii", 11, 1)), _nav(11, 0, "https://b.com/"), _cmd(7, struct.pack("<ii", 11, 0)),
                  _cmd(16, struct.pack("<iq", 11, 0)), _cmd(8, struct.pack("<ii", 1, 0)))
        self.assertEqual(parse_session_current_url(d), "https://a.com/")

    def test_lixo_nunca_levanta(self):
        for lixo in (b"", b"SNSS", b"NADA" * 10, _snss(b"\xff\xff\x06" + b"\x00" * 4), _snss(_cmd(6, b"\x01\x02"))):
            self.assertEqual(parse_session_current_url(lixo), "")

    def test_sem_arquivo_de_sessao(self):
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(session_current_url(Path(d)), "")


class Extension(unittest.TestCase):
    def test_instala_arquivos_e_config(self):
        with tempfile.TemporaryDirectory() as d:
            dest = install_extension(Path(d), 4321, "tok123", "p1")
            self.assertEqual(json.loads((dest / "config.json").read_text()), {"port": 4321, "token": "tok123", "pid": "p1"})
            man = json.loads((dest / "manifest.json").read_text())
            self.assertEqual(man["permissions"], ["tabs"])          # só a API de abas: nada de acesso às páginas
            self.assertNotIn("content_scripts", man)
            self.assertNotIn("host_permissions", man)

    def test_extensao_vai_nos_argumentos(self):
        with tempfile.TemporaryDirectory() as d:
            a = build_chrome_args("chromium", Path(d), "p1", "", "", Path(d) / "opus-ext")
            self.assertIn(f"--load-extension={Path(d) / 'opus-ext'}", a)
            self.assertFalse(any(x.startswith("--load-extension") for x in build_chrome_args("chromium", Path(d), "p1", "")))


class Comandos(unittest.TestCase):
    def test_validos(self):
        self.assertEqual(build_command("back", 5), {"cmd": "back", "id": 5})
        self.assertEqual(build_command("new", 0, ""), {"cmd": "new", "url": ""})
        self.assertEqual(build_command("navigate", 3, "https://a.com/"), {"cmd": "navigate", "id": 3, "url": "https://a.com/"})

    def test_invalidos_sao_recusados(self):
        for args in (("apagar_tudo",), ("close", -1), ("navigate", 1, "javascript:alert(1)"), ("navigate", 1, "file:///etc/passwd"),
                     ("new", 0, "chrome://settings"), ("navigate", 1, "https://a.com/\nx"), ("activate", "1")):
            self.assertIsNone(build_command(*args), args)

    def test_url_web(self):
        self.assertTrue(valid_web_url("https://x.com"))
        for u in ("", None, "ftp://x", "https://x\n", "https://" + "a" * 5000):
            self.assertFalse(valid_web_url(u))


if __name__ == "__main__":
    unittest.main()
