"""OpusBrowser - navegador multi-conta (Qt Quick).

Cada conta é um perfil isolado. Dois motores por perfil:
  - "chrome": Google Chrome real, uma instância por perfil (--user-data-dir próprio),
              embutida na nossa janela via XWayland. Tem vídeo (H.264), extensões e proxy.
  - "leve":   QtWebEngine embutido (sem codecs H.264/AAC).
Uso manual: sem automação, sem spoof de fingerprint.

Código em opus/: config, backend (disco), chrome_profile (args/prefs), chrome_host (embutir o Chrome).
"""
import os
import signal
import sys
from pathlib import Path

from PySide6.QtCore import QTimer, QUrl
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine
from PySide6.QtQuickControls2 import QQuickStyle
from PySide6.QtWebEngineQuick import QtWebEngineQuick

from opus.backend import Backend
from opus.chrome_host import ChromeHost
from opus.tabs_bridge import TabsBridge


def main():
    if "QT_QPA_PLATFORM" not in os.environ and os.environ.get("DISPLAY"):
        os.environ["QT_QPA_PLATFORM"] = "xcb"  # o modo Chrome embute janelas X11 (XWayland)
    QQuickStyle.setStyle("Basic")  # estilo neutro: o visual é todo nosso (QML)
    QtWebEngineQuick.initialize()
    app = QGuiApplication(sys.argv)
    app.setApplicationName("OpusBrowser")
    app.setOrganizationName("OpusBrowser")

    backend = Backend()
    bridge = TabsBridge()
    host = ChromeHost(backend.dir, bridge)
    app.aboutToQuit.connect(host.stopAll)
    # Ctrl+C / kill / logout fecham o app de forma limpa (e então os Chromes). O timer deixa o Python tratar o sinal.
    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, lambda *_: app.quit())
    tick = QTimer()
    tick.start(200)
    tick.timeout.connect(lambda: None)
    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("backend", backend)
    engine.rootContext().setContextProperty("chromeHost", host)
    engine.rootContext().setContextProperty("tabsBridge", bridge)
    engine.load(QUrl.fromLocalFile(str(Path(__file__).parent / "Main.qml")))
    if not engine.rootObjects():
        sys.exit(1)
    host.attach(engine.rootObjects()[0])
    sys.exit(app.exec())


if __name__ == "__main__":
    main()
