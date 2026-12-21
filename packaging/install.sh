#!/usr/bin/env bash
# Instala o OpusBrowser no menu de aplicativos do usuário (sem root). Desinstalar: ./install.sh --remove
set -e
here="$(cd "$(dirname "$0")" && pwd)"
# pacote autônomo: o instalador fica ao lado do binário; no código-fonte, fica em packaging/
if [ -x "$here/opusbrowser" ]; then app="$here"; exe="$here/opusbrowser"; else app="$(cd "$here/.." && pwd)"; exe="$app/run.sh"; fi
icons="$HOME/.local/share/icons/hicolor"
desk="$HOME/.local/share/applications/opusbrowser.desktop"
if [ "$1" = "--remove" ]; then
    rm -f "$desk" "$icons/scalable/apps/opusbrowser.svg" "$icons"/*/apps/opusbrowser.png
    update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
    echo "Removido."; exit 0
fi
mkdir -p "$icons/scalable/apps" "$(dirname "$desk")"
svg="$app/assets/icon.svg"; [ -f "$svg" ] || svg="$app/icon.svg"
cp "$svg" "$icons/scalable/apps/opusbrowser.svg"
if [ -f "$app/assets/icon.png" ]; then
    for s in 48 64 128 256 512; do
        mkdir -p "$icons/${s}x${s}/apps"
        if command -v magick >/dev/null; then magick "$app/assets/icon.png" -resize ${s}x${s} "$icons/${s}x${s}/apps/opusbrowser.png"
        elif command -v convert >/dev/null; then convert "$app/assets/icon.png" -resize ${s}x${s} "$icons/${s}x${s}/apps/opusbrowser.png"; fi
    done
fi
cat > "$desk" <<EOT
[Desktop Entry]
Type=Application
Name=OpusBrowser
Comment=Navegador multi-conta
Exec=$exe
Path=$app
Icon=opusbrowser
Terminal=false
Categories=Network;WebBrowser;
StartupWMClass=OpusBrowser
EOT
chmod +x "$desk"
update-desktop-database "$HOME/.local/share/applications" 2>/dev/null || true
gtk-update-icon-cache -f -t "$icons" 2>/dev/null || true
echo "Instalado: $desk"
