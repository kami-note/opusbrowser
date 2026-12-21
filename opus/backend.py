"""Ponte QML <-> disco: perfis salvos, rótulos de permissão e limpeza de dados."""
import json
import os
import shutil
from pathlib import Path

from PySide6.QtCore import QObject, QStandardPaths, Slot
from PySide6.QtWebEngineCore import QWebEnginePermission

from .config import ID_RE, PT_PERMISSIONS


class Backend(QObject):
    def __init__(self):
        super().__init__()
        base = QStandardPaths.writableLocation(QStandardPaths.AppConfigLocation)
        self.dir = Path(base)
        self.dir.mkdir(parents=True, exist_ok=True)
        self.file = self.dir / "profiles.json"

    @Slot(result=str)
    def loadProfiles(self):
        try:
            return self.file.read_text("utf-8")
        except OSError:
            return "[]"

    @Slot(str)
    def saveProfiles(self, data):
        try:
            json.loads(data)  # valida antes de gravar
        except ValueError:
            return
        tmp = self.file.with_suffix(".tmp")
        tmp.write_text(data, "utf-8")
        os.replace(tmp, self.file)

    @Slot(int, result=str)
    def permissionLabel(self, ptype):
        try:
            name = QWebEnginePermission.PermissionType(ptype).name
        except ValueError:
            name = ""
        return PT_PERMISSIONS.get(name, "usar um recurso do navegador")

    @Slot(str)
    def wipeProfile(self, profile_id):
        """Apaga os dados do perfil (motor leve e Chrome). O id é validado: nada fora das pastas do app."""
        if not ID_RE.fullmatch(profile_id or ""):
            return
        targets = []
        for loc in (QStandardPaths.AppDataLocation, QStandardPaths.CacheLocation):
            base = Path(QStandardPaths.writableLocation(loc)).resolve()
            targets.append((base, base / "QtWebEngine" / f"profile-{profile_id}"))
        cbase = self.dir.resolve()
        targets.append((cbase, cbase / "chrome" / profile_id))
        for base, target in targets:
            target = target.resolve()
            if base in target.parents and target.is_dir():
                shutil.rmtree(target, ignore_errors=True)
