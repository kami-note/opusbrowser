#!/usr/bin/env bash
# Gera dist/opusbrowser-linux-x86_64.tar.gz: pacote autônomo (Qt + Chromium embutido), sem precisar de Python.
# Requisitos para BUILDAR: uv (https://docs.astral.sh/uv/) e acesso à internet. Para USAR o pacote: veja o README.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$PWD"; work="$root/build"; out="$root/dist"
rm -rf "$work" && mkdir -p "$work" "$out"

echo "→ ambiente (Python 3.12 + PySide6 + PyInstaller)"
uv venv --python 3.12 -q "$work/venv"
uv pip install -q --python "$work/venv/bin/python" -r requirements.txt pyinstaller

echo "→ PyInstaller"
"$work/venv/bin/pyinstaller" --noconfirm --name opusbrowser --distpath "$work/dist" --workpath "$work/tmp" --specpath "$work" \
  --add-data "$root/Main.qml:." --add-data "$root/qml:qml" --add-data "$root/opus/extension:opus/extension" \
  --collect-all PySide6 main.py >/dev/null
app="$work/dist/opusbrowser"; qt="$app/_internal/PySide6"

echo "→ removendo o que o app não usa"
( cd "$qt/Qt/lib" && rm -f libQt63D* libQt6Bluetooth* libQt6Charts* libQt6CanvasPainter* libQt6DataVisualization* libQt6Designer* \
    libQt6Graphs* libQt6Help* libQt6HttpServer* libQt6Labs* libQt6Location* libQt6Lottie* libQt6Multimedia* libQt6Nfc* libQt6Quick3D* \
    libQt6QuickControls2{Fusion,Imagine,Material,Universal,FluentWinUI3,Native}* libQt6QuickDialogs2* libQt6QuickParticles* \
    libQt6RemoteObjects* libQt6Scxml* libQt6Sensors* libQt6Serial* libQt6SpatialAudio* libQt6Sql* libQt6StateMachine* libQt6Test* \
    libQt6TextToSpeech* libQt6VirtualKeyboard* libQt6QuickTest* libQt6QmlDesignSupport* libQt6QmlLocalStorage* libQt6QmlXmlListModel* \
    libQt6QuickEffects* libQt6QuickShapes* libQt6NetworkAuth* libQt6Pdf* libQt6EglFs* libQt6FFmpegStub* libavcodec* libavformat* libavutil* )
( cd "$qt/Qt/qml" && rm -rf Qt3D QtQuick3D QtCharts QtDataVisualization QtGraphs QtLocation QtMultimedia QtTextToSpeech QtSensors \
    QtBluetooth QtNfc QtRemoteObjects QtScxml QtTest QtQuick/Controls/{Fusion,Imagine,Material,Universal,FluentWinUI3,Windows,macOS,iOS,designer} \
    QtQuick/Dialogs QtQuick/Particles QtQuick/VirtualKeyboard QtQuick/tooling Qt/labs QtQuick/Shapes QtQuick/Effects Qt5Compat )
find "$qt/Qt/translations" -maxdepth 1 -name '*.qm' -delete
( cd "$qt" && rm -rf include typesystems glue scripts support Qt/metatypes Qt/libexec/{qmlcachegen,qmlimportscanner,qmltyperegistrar,rcc,uic} \
    && rm -f Qt3D*.abi3.so QtBluetooth* QtCharts* QtDataVis* QtGraphs* QtMultimedia* QtQuick3D* QtLocation* QtNfc* QtSensors* QtSql* QtTest* \
       QtTextToSpeech* QtDesigner* QtHelp* QtHttpServer* QtRemoteObjects* QtScxml* QtSerial* QtSpatialAudio* QtStateMachine* QtVirtualKeyboard* )

echo "→ montando o pacote"
cp assets/icon.svg README.md "$app/"; cp packaging/install.sh "$app/instalar.sh"; mkdir -p "$app/docs" && cp docs/LEGALIDADE.md "$app/docs/"
mv "$app" "$work/opusbrowser"
tar -czf "$out/opusbrowser-linux-x86_64.tar.gz" -C "$work" opusbrowser
( cd "$out" && sha256sum opusbrowser-linux-x86_64.tar.gz > opusbrowser-linux-x86_64.tar.gz.sha256 )
rm -rf "$work"; ls -lh "$out"
