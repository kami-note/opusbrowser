"""Constantes compartilhadas."""
import re

ID_RE = re.compile(r"[a-z0-9]+")                                    # id de perfil (vira nome de pasta)
PROXY_RE = re.compile(r"(https?|socks4|socks5)://[A-Za-z0-9.\-]+:\d{1,5}")
CHROME_BINS = ("google-chrome-stable", "google-chrome")      # Google Chrome: perfis antigos (guardam o login com a chave dele)
CHROMIUM_BINS = ("chromium-browser", "chromium")             # Chromium: perfis novos (aceita a extensão de abas e toca H.264 via ffmpeg do sistema)

# Nomes (pt-BR) dos pedidos de permissão do QtWebEngine, pelo nome do enum QWebEnginePermission.PermissionType.
PT_PERMISSIONS = {
    "MediaAudioCapture": "usar o microfone",
    "MediaVideoCapture": "usar a câmera",
    "MediaAudioVideoCapture": "usar a câmera e o microfone",
    "DesktopVideoCapture": "compartilhar sua tela",
    "DesktopAudioVideoCapture": "compartilhar sua tela e o áudio",
    "MouseLock": "controlar o ponteiro do mouse",
    "Notifications": "enviar notificações",
    "Geolocation": "ver sua localização",
    "ClipboardReadWrite": "ler a área de transferência",
    "LocalFontsAccess": "ver as fontes instaladas",
}
