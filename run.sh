#!/usr/bin/env bash
# O modo Chrome embute janelas X11, então rodamos o Qt via XWayland (precisa de DISPLAY).
cd "$(dirname "$0")" || exit 1
forced=0
if [ -z "$QT_QPA_PLATFORM" ] && [ -n "$DISPLAY" ]; then
    export QT_QPA_PLATFORM=xcb
    forced=1
fi
.venv/bin/python main.py "$@"
rc=$?
# Se o Qt abortou ao iniciar no modo X11 que nós forçamos, tenta de novo no modo padrão.
if [ "$rc" -eq 134 ] && [ "$forced" -eq 1 ]; then
    echo "Modo X11 indisponível; tentando o modo padrão (sem Chrome embutido)." >&2
    unset QT_QPA_PLATFORM
    exec .venv/bin/python main.py "$@"
fi
exit "$rc"
