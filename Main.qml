import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtWebEngine
import "qml"
import "qml/Util.js" as Util

ApplicationWindow {
    id: root
    width: 1360; height: 820
    minimumWidth: 900; minimumHeight: 560
    visible: true
    title: "OpusBrowser"
    color: "#ffffff"

    // ---- tema claro ----
    readonly property color fg: Theme.fg
    readonly property color dim: Theme.dim
    readonly property color line: Theme.line
    readonly property color soft: Theme.soft
    readonly property color accent: Theme.accent
    readonly property color accentSoft: Theme.accentSoft
    readonly property color danger: Theme.danger
    readonly property var swatches: Theme.swatches
    readonly property var tagStyles: Theme.tagStyles
    readonly property string defaultHome: "https://duckduckgo.com"

    // ---- estado ----
    ListModel { id: profiles }  // id,name,color,home,description,folder,tags(csv),created,lastOpened
    ListModel { id: folders }   // name
    ListModel { id: tabs }      // profileId,title,url,loaded,icon,engine
    readonly property alias profilesModel: profiles   // para as páginas extraídas (qml/)
    readonly property alias tabsModel: tabs
    property int page: 0        // 0 = perfis, 1 = navegador
    property int current: -1
    property var profileObjs: ({})
    property var rows: []
    property var folderTabs: [{ name: "", label: "Todos os perfis" }]
    property var pendingWipe: []
    property string folderFilter: ""   // "" = todos
    property string tagFilter: ""
    property string search: ""
    property string chosenColor: swatches[0]
    property var selected: ({})
    readonly property int selCount: Object.keys(selected).length
    property var moveChoices: [{ name: "", label: "Sem pasta" }]
    property var chromeReady: ({})
    property string notice: ""
    property bool hideChromeBar: true      // esconde as abas/endereço do Chrome e usa a barra do app
    property var chromeTitles: ({})        // perfil -> título da aba ativa do Chrome
    property var chromeTabs: ({})          // perfil -> abas do Chromium (vindas da extensão 'OpusBrowser Abas')

    function curTabs() { return chromeTabs[currentProfileId()] || [] }
    function activeChromeTab() { const l = curTabs(); for (let i = 0; i < l.length; i++) if (l[i].active) return l[i]; return null }
    // Aciona o navegador do perfil: pela extensão se ela estiver conectada (confiável), senão por atalho de teclado (Chrome).
    function chromeCmd(name) {
        const pid = currentProfileId(); if (!pid) return
        const t = activeChromeTab()
        if (!t) { chromeHost.shortcut(pid, name); return }
        const l = curTabs()
        if (name === "newtab") tabsBridge.action(pid, "new", 0, "")
        else if (name === "close") tabsBridge.action(pid, "close", t.id, "")
        else if (name === "prev" || name === "next") {
            const j = (l.indexOf(t) + (name === "next" ? 1 : -1) + l.length) % l.length
            tabsBridge.action(pid, "activate", l[j].id, "")
        } else tabsBridge.action(pid, name, t.id, "")   // back, forward, reload
    }
    readonly property bool overlayOpen: confirm.opened || bulkConfirm.opened || bulkTagDialog.opened || folderDialog.opened
                                        || permDialog.opened || profileDialog.opened || rowMenu.visible || folderMenu.visible || moveMenu.visible || tabMenu.visible || webMenu.visible
    readonly property bool currentIsChrome: { current; tabs.count; return isChromeTab(current) }

    function profileIndex(id) { for (let i = 0; i < profiles.count; i++) if (profiles.get(i).id === id) return i; return -1 }
    function colorOf(id) { const i = profileIndex(id); return i < 0 ? dim : profiles.get(i).color }
    function nameOf(id) { const i = profileIndex(id); return i < 0 ? "" : profiles.get(i).name }
    function currentProfileId() { return current >= 0 && current < tabs.count ? tabs.get(current).profileId : "" }
    function engineOf(id) { const i = profileIndex(id); return i < 0 ? "leve" : (profiles.get(i).engine || "leve") }
    function isChromeTab(i) { return i >= 0 && i < tabs.count && tabs.get(i).engine === "chrome" }
    function chromeTabIndex(id) { for (let i = 0; i < tabs.count; i++) if (tabs.get(i).profileId === id && tabs.get(i).engine === "chrome") return i; return -1 }
    function chromeCount() { let n = 0; for (let i = 0; i < tabs.count; i++) if (tabs.get(i).engine === "chrome") n++; return n }
    function tabsOf(id) { let n = 0; for (let i = 0; i < tabs.count; i++) if (tabs.get(i).profileId === id) n++; return n }
    function tagList(csv) { return Util.tagList(csv) }
    function tagStyle(t) { return Util.tagStyle(t, tagStyles) }
    function allTags() { const s = {}; for (let i = 0; i < profiles.count; i++) tagList(profiles.get(i).tags).forEach(t => s[t] = 1); return Object.keys(s).sort() }

    function ago(ms) { return Util.ago(ms) }
    function normalize(s) { return Util.normalize(s) }

    function rebuildFolders() {
        const a = [{ name: "", label: "Todos os perfis" }]
        for (let i = 0; i < folders.count; i++) a.push({ name: folders.get(i).name, label: folders.get(i).name })
        folderTabs = a
        const m = [{ name: "", label: "Sem pasta" }]
        for (let i = 0; i < folders.count; i++) m.push({ name: folders.get(i).name, label: folders.get(i).name })
        moveChoices = m
    }

    function toggleSel(id) { const o = Object.assign({}, selected); if (o[id]) delete o[id]; else o[id] = true; selected = o }
    function clearSel() { selected = ({}) }
    function allVisibleSelected() { return rows.length > 0 && rows.every(r => selected[r.id]) }
    function toggleAllVisible() {
        if (allVisibleSelected()) { clearSel(); return }
        const o = {}; rows.forEach(r => o[r.id] = true); selected = o
    }
    function selectedIds() { return Object.keys(selected) }
    function bulkMove(folder) {
        selectedIds().forEach(id => { const i = profileIndex(id); if (i >= 0) profiles.setProperty(i, "folder", folder) })
        clearSel(); persist(); rebuild()
    }
    function bulkTag(tag) {
        tag = tag.trim().replace(/,/g, "")
        if (!tag) return
        selectedIds().forEach(id => {
            const i = profileIndex(id); if (i < 0) return
            const t = tagList(profiles.get(i).tags)
            if (t.indexOf(tag) < 0) { t.push(tag); profiles.setProperty(i, "tags", t.join(",")) }
        })
        clearSel(); persist(); rebuild()
    }
    function bulkDelete() { const ids = selectedIds(); clearSel(); ids.forEach(id => removeProfile(id)) }

    function rebuild() {
        const q = search.trim().toLowerCase()
        const out = []
        for (let i = 0; i < profiles.count; i++) {
            const p = profiles.get(i)
            if (folderFilter && p.folder !== folderFilter) continue
            if (tagFilter && tagList(p.tags).indexOf(tagFilter) < 0) continue
            if (q && p.name.toLowerCase().indexOf(q) < 0 && p.id.toLowerCase().indexOf(q) < 0) continue
            out.push({ id: p.id, name: p.name, color: p.color, description: p.description, folder: p.folder,
                       tags: tagList(p.tags), created: p.created, lastOpened: p.lastOpened, open: tabsOf(p.id), engine: p.engine || "leve" })
        }
        out.sort((a, b) => b.created - a.created)  // mais novos primeiro
        rows = out
    }
    onSearchChanged: rebuild()
    onFolderFilterChanged: rebuild()
    onTagFilterChanged: rebuild()

    function persist() {
        const ps = [], fs = []
        for (let i = 0; i < profiles.count; i++) {
            const p = profiles.get(i)
            if (p.temp) continue
            ps.push({ id: p.id, name: p.name, color: p.color, home: p.home, description: p.description,
                      folder: p.folder, tags: p.tags, created: p.created, lastOpened: p.lastOpened, engine: p.engine, proxy: p.proxy })
        }
        for (let i = 0; i < folders.count; i++) fs.push(folders.get(i).name)
        const sess = []
        let cur = -1
        for (let i = 0; i < tabs.count; i++) {
            const t = tabs.get(i), pi = profileIndex(t.profileId)
            if (pi < 0 || profiles.get(pi).temp) continue   // abas de perfil temporário não voltam
            if (i === current) cur = sess.length
            sess.push({ profileId: t.profileId, title: t.title, url: t.url, engine: t.engine })
        }
        backend.saveProfiles(JSON.stringify({ profiles: ps, folders: fs, pendingWipe: pendingWipe, session: sess, current: cur }))
    }

    function persistSoon() { persistTimer.restart() }
    Timer { id: persistTimer; interval: 1500; onTriggered: root.persist() }

    function ensureProfile(id) {
        if (!profileObjs[id]) {
            const pi = profileIndex(id)
            // perfil temporário: sem storageName = Chromium em modo "off the record" (nada vai ao disco)
            const proto = profileComp.createObject(root, (pi >= 0 && profiles.get(pi).temp) ? {} : { storageName: "profile-" + id })
            const inst = proto.instance()
            inst.downloadRequested.connect(function (d) { d.accept() })
            profileObjs[id] = { proto: proto, inst: inst }
        }
        return profileObjs[id].inst
    }

    function openTab(profileId, url) {
        const pi = profileIndex(profileId)
        if (pi < 0) return
        if (profiles.get(pi).engine === "chrome") {
            // Chrome: UMA aba nossa por perfil; as abas de verdade ficam dentro do Chrome
            const ci = chromeTabIndex(profileId)
            if (ci >= 0) { current = ci; return }
            tabs.append({ profileId: profileId, title: "Chrome · " + profiles.get(pi).name, url: profiles.get(pi).home, loaded: true, icon: "", engine: "chrome" })
            current = tabs.count - 1
            profiles.setProperty(pi, "lastOpened", Date.now())
            persist(); rebuild()
            return
        }
        ensureProfile(profileId)
        tabs.append({ profileId: profileId, title: "Nova aba", url: url || profiles.get(pi).home, loaded: true, icon: "", engine: "leve" })
        current = tabs.count - 1
        profiles.setProperty(pi, "lastOpened", Date.now())
        persist(); rebuild()
    }

    function startProfile(id) {
        for (let i = tabs.count - 1; i >= 0; i--) if (tabs.get(i).profileId === id) { current = i; page = 1; return }
        openTab(id); page = 1
    }

    function removeTabAt(i) {
        if (i < 0 || i >= tabs.count) return
        if (isChromeTab(i)) {
            const pid = tabs.get(i).profileId
            chromeHost.stop(pid)
            const o = Object.assign({}, chromeReady); delete o[pid]; chromeReady = o
        }
        tabs.remove(i)
    }

    function closeOtherTabs(keep) {
        if (keep < 0 || keep >= tabs.count) return
        for (let i = tabs.count - 1; i >= 0; i--) if (i !== keep) removeTabAt(i)
        current = 0
        cleanupTemps(); persistSoon(); rebuild()
    }

    function reloadTab(i) {
        current = i
        if (isChromeTab(i)) chromeCmd("reload"); else if (view(i)) view(i).reload()
    }

    function newTabInCurrent() {
        const id = currentProfileId()
        if (!id) return
        if (engineOf(id) === "chrome") chromeHost.newTab(id); else openTab(id)
    }

    function dropChromeTab(pid) {
        const o = Object.assign({}, chromeReady); delete o[pid]; chromeReady = o
        for (let i = tabs.count - 1; i >= 0; i--) if (tabs.get(i).profileId === pid && tabs.get(i).engine === "chrome") tabs.remove(i)
        if (current >= tabs.count) current = tabs.count - 1
        persistSoon(); rebuild()
    }

    // mantém as janelas do Chrome no lugar certo (e escondidas quando algo as cobriria)
    function syncChrome() {
        const r = chromeArea.mapToItem(null, 0, 0)
        const dpr = Screen.devicePixelRatio || 1
        chromeHost.setTopCut(hideChromeBar ? Math.round(86 * dpr) : 0)   // 86 = altura (px lógicos) das abas+endereço do Chrome
        for (let i = 0; i < tabs.count; i++) {
            const t = tabs.get(i)
            if (t.engine !== "chrome" || !t.loaded) continue
            const pi = profileIndex(t.profileId)
            if (pi < 0) continue
            if (!chromeHost.isStarted(t.profileId)) chromeHost.ensure(t.profileId, profiles.get(pi).home, profiles.get(pi).proxy || "", profiles.get(pi).color)
            const vis = page === 1 && i === current && !overlayOpen && root.visible && root.visibility !== Window.Minimized
            chromeHost.place(t.profileId, Math.round(r.x * dpr), Math.round(r.y * dpr), Math.round(chromeArea.width * dpr), Math.round(chromeArea.height * dpr), vis)
        }
    }
    Timer { id: chromeSync; interval: 120; repeat: true; running: root.chromeCount() > 0; onTriggered: root.syncChrome() }
    Connections {
        target: tabsBridge
        function onTabsChanged(pid, json) {
            const o = Object.assign({}, root.chromeTabs); o[pid] = JSON.parse(json); root.chromeTabs = o
            const a = o[pid].find(t => t.active); if (a) { const c = Object.assign({}, root.chromeTitles); c[pid] = a.title; root.chromeTitles = c }
        }
        function onConnectedChanged(pid, on) { if (!on) { const o = Object.assign({}, root.chromeTabs); delete o[pid]; root.chromeTabs = o } }
    }
    Connections {
        target: chromeHost
        function onReady(pid) { const o = Object.assign({}, root.chromeReady); o[pid] = true; root.chromeReady = o }
        function onClosed(pid) { root.dropChromeTab(pid) }
        function onUrlRead(pid, u) { if (url.activeFocus && pid === root.currentProfileId()) { url.text = u; url.selectAll() } }
        function onTitleChanged(pid, title) { const o = Object.assign({}, root.chromeTitles); o[pid] = title; root.chromeTitles = o }
        function onFailed(pid, msg) { root.notice = msg; root.dropChromeTab(pid) }
    }

    function stopProfile(id) {
        for (let i = tabs.count - 1; i >= 0; i--) if (tabs.get(i).profileId === id) removeTabAt(i)
        if (current >= tabs.count) current = tabs.count - 1
        cleanupTemps(); persistSoon(); rebuild()
    }

    function closeTab(i) {
        removeTabAt(i)
        if (current >= tabs.count) current = tabs.count - 1
        cleanupTemps(); persistSoon(); rebuild()
    }

    function quickProfile() {
        const id = "tmp" + Date.now().toString(36)
        profiles.append({ id: id, name: "Perfil rápido", color: "#64748b", home: defaultHome, description: "Temporário: some ao fechar as abas",
                          folder: "", tags: "temporário", created: Date.now(), lastOpened: Date.now(), temp: true, engine: "leve", proxy: "" })
        openTab(id); page = 1
    }

    function cleanupTemps() {
        for (let i = profiles.count - 1; i >= 0; i--) {
            const p = profiles.get(i)
            if (p.temp && tabsOf(p.id) === 0) { delete profileObjs[p.id]; profiles.remove(i) }
        }
    }

    function saveProfile(id, f) {
        if (id) {
            const i = profileIndex(id)
            if (i >= 0) profiles.set(i, { name: f.name, description: f.description, folder: f.folder, tags: f.tags, color: f.color, home: f.home, engine: f.engine, proxy: f.proxy })
        } else {
            profiles.append({ id: Date.now().toString(36) + Math.random().toString(36).slice(2, 6), name: f.name, color: f.color,
                              home: f.home, description: f.description, folder: f.folder, tags: f.tags, created: Date.now(), lastOpened: 0, temp: false, engine: f.engine, proxy: f.proxy })
        }
        persist(); rebuild()
    }

    function removeProfile(id) {
        if (selected[id]) { const o = Object.assign({}, selected); delete o[id]; selected = o }
        stopProfile(id)
        delete profileObjs[id]
        pendingWipe = pendingWipe.concat([id])
        backend.wipeProfile(id)  // tenta agora; o que ficar preso é apagado na próxima abertura
        profiles.remove(profileIndex(id))
        persist(); rebuild()
    }

    function addFolder(name) {
        name = name.trim()
        if (!name) return
        for (let i = 0; i < folders.count; i++) if (folders.get(i).name === name) return
        folders.append({ name: name }); rebuildFolders(); persist()
    }

    function removeFolder(name) {
        for (let i = 0; i < profiles.count; i++) if (profiles.get(i).folder === name) profiles.setProperty(i, "folder", "")
        for (let i = 0; i < folders.count; i++) if (folders.get(i).name === name) { folders.remove(i); break }
        if (folderFilter === name) folderFilter = ""
        rebuildFolders(); persist(); rebuild()
    }


    Component {
        id: profileComp
        WebEngineProfilePrototype {
            persistentCookiesPolicy: WebEngineProfile.ForcePersistentCookies
        }
    }

    Component.onCompleted: {
        try {
            let d = JSON.parse(backend.loadProfiles())
            if (Array.isArray(d)) { d = { profiles: d, folders: [] } }
            ;(d.folders || []).forEach(n => folders.append({ name: n }))
            pendingWipe = (d.pendingWipe || []).filter(id => !(d.profiles || []).some(p => p.id === id) || false)
            pendingWipe.forEach(id => backend.wipeProfile(id))
            pendingWipe = []  // apagado antes de qualquer perfil subir, então nada ficou preso
            let t = Date.now()
            ;(d.profiles || []).forEach(p => profiles.append({
                id: p.id, name: p.name || "Conta", color: p.color || swatches[0], home: p.home || defaultHome,
                description: p.description || "", folder: p.folder || "", tags: p.tags || "",
                created: p.created || t--, lastOpened: p.lastOpened || 0, temp: false, engine: p.engine || "leve", proxy: p.proxy || "" }))
            ;(d.session || []).forEach(x => {
                if (profileIndex(x.profileId) < 0) return
                const eng = engineOf(x.profileId)
                if (eng === "chrome") {
                    if (chromeTabIndex(x.profileId) >= 0) return   // uma aba nossa por perfil Chrome
                    tabs.append({ profileId: x.profileId, title: x.title || "Chrome", url: x.url || "", loaded: false, icon: "", engine: "chrome" })
                } else {
                    ensureProfile(x.profileId)
                    tabs.append({ profileId: x.profileId, title: x.title || "Aba", url: x.url, loaded: false, icon: "", engine: "leve" })
                }
            })
            current = tabs.count ? Math.max(0, Math.min(d.current === undefined ? 0 : d.current, tabs.count - 1)) : -1
        } catch (e) { console.warn("perfis:", e) }
        rebuildFolders(); rebuild()
    }

    // ---- atalhos ----
    function view(i) { const l = i >= 0 && i < tabsRepeater.count ? tabsRepeater.itemAt(i) : null; return l ? l.item : null }
    function ensureLoaded() {
        if (current >= 0 && current < tabs.count && !tabs.get(current).loaded) tabs.setProperty(current, "loaded", true)
    }
    onCurrentChanged: ensureLoaded()
    Shortcut { sequence: "Ctrl+T"; onActivated: { newTabInCurrent(); page = 1 } }
    Shortcut { sequence: "Ctrl+W"; onActivated: if (page === 1 && current >= 0) closeTab(current) }
    Shortcut { sequence: "Ctrl+L"; onActivated: { page = 1; url.forceActiveFocus(); url.selectAll() } }
    Shortcut { sequence: "Ctrl+R"; onActivated: if (view(current)) view(current).reload() }
    Shortcut { sequence: "Ctrl+Tab"; onActivated: if (tabs.count) { current = (current + 1) % tabs.count; page = 1 } }
    Shortcut { sequence: "Ctrl+Shift+Tab"; onActivated: if (tabs.count) { current = (current - 1 + tabs.count) % tabs.count; page = 1 } }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // ===== trilho lateral de ícones =====
        Rail {
            Layout.fillHeight: true
            Layout.preferredWidth: 56
            page: root.page
            tabCount: tabs.count
            onSelected: pg => root.page = pg
        }

        // ===== páginas =====
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: root.page

            // ---------- PERFIS ----------
            ProfilesPage { app: root }

            // ---------- NAVEGADOR ----------
            ColumnLayout {
                spacing: 0

                Rectangle {   // aviso (ex.: Chrome não abriu)
                    Layout.fillWidth: true
                    Layout.preferredHeight: root.notice ? 38 : 0
                    visible: root.notice !== ""
                    color: "#fff1f0"
                    Label { anchors.verticalCenter: parent.verticalCenter; x: 14; text: root.notice; color: root.danger; font.pixelSize: 13; elide: Text.ElideRight; width: parent.width - 60 }
                    Label { anchors.verticalCenter: parent.verticalCenter; anchors.right: parent.right; anchors.rightMargin: 14; text: "✕"; color: root.danger; TapHandler { onTapped: root.notice = "" } }
                }

                // abas
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 44
                    color: root.soft
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8; anchors.topMargin: 6
                        spacing: 4
                        ListView {
                            id: tabBar
                            Layout.fillWidth: true; Layout.fillHeight: true
                            orientation: ListView.Horizontal
                            model: tabs
                            spacing: 4
                            clip: true
                            interactive: contentWidth > width
                            delegate: Rectangle {
                                readonly property bool sel: index === root.current
                                width: Math.min(230, Math.max(130, (tabBar.width - 40) / Math.max(1, tabs.count) - 4))
                                height: tabBar.height
                                radius: 8
                                color: sel ? "#fff" : (tabHover.hovered ? "#eceef2" : "transparent")
                                border.color: sel ? root.line : "transparent"
                                Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: 10; anchors.rightMargin: 10; height: 3; radius: 2; color: root.colorOf(model.profileId); opacity: sel ? 1 : 0.5 }
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12; anchors.rightMargin: 6; anchors.topMargin: 4
                                    spacing: 6
                                    Item {
                                        Layout.preferredWidth: 16; Layout.preferredHeight: 16
                                        Image { id: fav; anchors.fill: parent; source: model.icon; sourceSize: Qt.size(32, 32); visible: status === Image.Ready; asynchronous: true }
                                        Rectangle { visible: !fav.visible; anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: root.colorOf(model.profileId); opacity: model.loaded ? 1 : 0.45 }
                                    }
                                    Label { text: model.title; color: sel ? root.fg : root.dim; elide: Text.ElideRight; Layout.fillWidth: true; font.pixelSize: 12 }
                                    ToolButton {
                                        Layout.preferredWidth: 22; Layout.preferredHeight: 22
                                        visible: sel || tabHover.hovered
                                        onClicked: root.closeTab(index)
                                        background: Rectangle { radius: 5; color: parent.hovered ? "#e3e6ec" : "transparent" }
                                        contentItem: Label { text: "✕"; color: root.dim; font.pixelSize: 10; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                                    }
                                }
                                HoverHandler { id: tabHover }
                                TapHandler { onTapped: root.current = index }
                                TapHandler { acceptedButtons: Qt.MiddleButton; onTapped: root.closeTab(index) }
                                TapHandler { acceptedButtons: Qt.RightButton; onTapped: root.showTabMenu(index) }   // botão direito na aba
                            }
                        }
                        ToolButton {
                            Layout.preferredWidth: 30; Layout.preferredHeight: 30
                            enabled: root.currentProfileId() !== ""
                            ToolTip.visible: hovered; ToolTip.text: "Nova aba na conta atual (Ctrl+T)"
                            onClicked: root.newTabInCurrent()
                            background: Rectangle { radius: 6; color: parent.hovered ? "#e3e6ec" : "transparent" }
                            contentItem: Label { text: "＋"; color: parent.enabled ? root.fg : root.dim; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        }
                    }
                }

                // abas internas do Chromium (vindas da extensão): a barra de abas do Chrome fica escondida, então mostramos aqui
                Rectangle {
                    Layout.fillWidth: true
                    visible: root.currentIsChrome && root.hideChromeBar && root.curTabs().length > 0
                    Layout.preferredHeight: visible ? 34 : 0
                    color: "#fff"
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.line }
                    ListView {
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; anchors.topMargin: 4; anchors.bottomMargin: 2
                        orientation: ListView.Horizontal; spacing: 4; clip: true; interactive: contentWidth > width
                        model: root.curTabs()
                        delegate: Rectangle {
                            required property var modelData
                            width: Math.min(220, Math.max(110, (ListView.view.width - 20) / Math.max(1, ListView.view.count) - 4)); height: 28; radius: 6
                            color: modelData.active ? root.accentSoft : (tHover.hovered ? root.soft : "transparent")
                            RowLayout {
                                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 2; spacing: 4
                                Label { text: modelData.title || modelData.url || "Nova aba"; color: modelData.active ? root.accent : root.fg; elide: Text.ElideRight; Layout.fillWidth: true; font.pixelSize: 12 }
                                ToolButton {
                                    Layout.preferredWidth: 22; Layout.preferredHeight: 22; visible: modelData.active || tHover.hovered
                                    onClicked: tabsBridge.action(root.currentProfileId(), "close", modelData.id, "")
                                    background: Rectangle { radius: 5; color: parent.hovered ? "#e3e6ec" : "transparent" }
                                    contentItem: Label { text: "✕"; color: root.dim; font.pixelSize: 10; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                                }
                            }
                            HoverHandler { id: tHover }
                            TapHandler { onTapped: tabsBridge.action(root.currentProfileId(), "activate", modelData.id, "") }
                        }
                    }
                }

                // navegação: nas abas do Chrome ela aciona o Chrome (atalhos fixos), nas leves aciona o web view
                Rectangle {
                    Layout.fillWidth: true
                    visible: root.current >= 0
                    Layout.preferredHeight: visible ? 46 : 0
                    color: "#fff"
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.line }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10; anchors.rightMargin: 12
                        spacing: 4
                        Repeater {
                            model: [
                                { t: "←", tip: "Voltar", name: "back", on: () => view(root.current) && view(root.current).goBack(), en: () => view(root.current) && view(root.current).canGoBack },
                                { t: "→", tip: "Avançar", name: "forward", on: () => view(root.current) && view(root.current).goForward(), en: () => view(root.current) && view(root.current).canGoForward },
                                { t: "⟳", tip: "Recarregar", name: "reload", on: () => view(root.current) && view(root.current).reload(), en: () => !!view(root.current) }
                            ]
                            delegate: ToolButton {
                                Layout.preferredWidth: 32; Layout.preferredHeight: 32
                                enabled: root.currentIsChrome || modelData.en()
                                ToolTip.visible: hovered; ToolTip.text: modelData.tip
                                onClicked: root.currentIsChrome ? root.chromeCmd(modelData.name) : modelData.on()
                                background: Rectangle { radius: 6; color: parent.hovered && parent.enabled ? root.soft : "transparent" }
                                contentItem: Label { text: modelData.t; color: parent.enabled ? root.fg : "#c5c9d2"; font.pixelSize: 16; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                            }
                        }
                        Repeater {   // controles das abas internas do Chrome (só nas abas Chrome)
                            model: [
                                { t: "‹", tip: "Aba anterior do Chrome", name: "prev" },
                                { t: "›", tip: "Próxima aba do Chrome", name: "next" },
                                { t: "＋", tip: "Nova aba no Chrome", name: "newtab" },
                                { t: "✕", tip: "Fechar esta aba do Chrome", name: "close" }
                            ]
                            delegate: ToolButton {
                                visible: root.currentIsChrome
                                Layout.preferredWidth: visible ? 30 : 0; Layout.preferredHeight: 32
                                ToolTip.visible: hovered; ToolTip.text: modelData.tip
                                onClicked: root.chromeCmd(modelData.name)
                                background: Rectangle { radius: 6; color: parent.hovered ? root.soft : "transparent" }
                                contentItem: Label { text: modelData.t; color: root.fg; font.pixelSize: 16; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                            }
                        }
                        Field {
                            id: url
                            Layout.fillWidth: true
                            placeholderText: root.currentIsChrome && !root.activeChromeTab() ? "Endereço — Enter abre em uma aba nova" : "Pesquise ou digite um endereço"
                            onActiveFocusChanged: if (activeFocus && root.currentIsChrome) {
                                const t = root.activeChromeTab()
                                if (t) { text = t.url; selectAll() } else chromeHost.readUrl(root.currentProfileId())
                            }
                            Binding on text { when: !url.activeFocus; value: root.currentIsChrome ? (root.chromeTitles[root.currentProfileId()] || "") : (root.current >= 0 && root.current < tabs.count ? tabs.get(root.current).url : "") }
                            onAccepted: {
                                if (root.currentIsChrome) {
                                    const t = root.activeChromeTab()
                                    if (t) tabsBridge.action(root.currentProfileId(), "navigate", t.id, root.normalize(text))   // na MESMA aba
                                    else chromeHost.openUrl(root.currentProfileId(), root.normalize(text))                       // sem extensão: aba nova
                                }
                                else { const v = root.view(root.current); if (v) v.url = root.normalize(text) }
                                focus = false
                            }
                        }
                        ToolButton {   // mostra/esconde a barra de abas e endereço do próprio Chrome
                            visible: root.currentIsChrome
                            Layout.preferredWidth: visible ? 30 : 0; Layout.preferredHeight: 32
                            ToolTip.visible: hovered; ToolTip.text: root.hideChromeBar ? "Mostrar a barra do Chrome (extensões, cadeado)" : "Esconder a barra do Chrome"
                            onClicked: root.hideChromeBar = !root.hideChromeBar
                            background: Rectangle { radius: 6; color: parent.hovered ? root.soft : "transparent" }
                            contentItem: Label { text: root.hideChromeBar ? "▾" : "▴"; color: root.dim; font.pixelSize: 14; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
                        }
                        Chip {
                            visible: root.currentProfileId() !== ""
                            label: root.nameOf(root.currentProfileId())
                            st: [Qt.lighter(root.colorOf(root.currentProfileId()), 1.9), root.colorOf(root.currentProfileId()), root.colorOf(root.currentProfileId())]
                        }
                    }
                }

                Item {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    Item { id: chromeArea; anchors.fill: parent }   // onde a janela do Chrome é encaixada
                    Label {
                        anchors.centerIn: parent
                        visible: root.currentIsChrome && !root.chromeReady[root.currentProfileId()]
                        text: "Abrindo o Chrome…"; color: root.dim; font.pixelSize: 16
                    }
                    Repeater {
                        id: tabsRepeater
                        model: tabs
                        delegate: Loader {
                            anchors.fill: parent
                            active: model.loaded && model.engine !== "chrome"   // aba restaurada só carrega quando você abre
                            visible: index === root.current
                            sourceComponent: WebEngineView {
                                profile: root.ensureProfile(model.profileId)
                                Component.onCompleted: url = model.url   // só o endereço inicial; depois a aba navega sozinha
                                onTitleChanged: if (index < tabs.count && title) tabs.setProperty(index, "title", title)
                                onIconChanged: if (index < tabs.count) tabs.setProperty(index, "icon", icon.toString())
                                onUrlChanged: if (index < tabs.count) { tabs.setProperty(index, "url", url.toString()); root.persistSoon() }
                                onNewWindowRequested: function (request) { root.openTab(model.profileId, request.requestedUrl.toString()) }
                                // botão direito dentro da página (motor Leve; o Chrome tem o menu dele)
                                onContextMenuRequested: function (request) {
                                    request.accepted = true
                                    root.showWebMenu(this, request.linkUrl.toString(), request.selectedText, request.isContentEditable)
                                }
                                // câmera, microfone, localização etc.: o app pergunta antes de liberar
                                onPermissionRequested: function (permission) { root.askPermission(model.profileId, permission) }
                            }
                        }
                    }
                    Column {
                        anchors.centerIn: parent
                        visible: tabs.count === 0
                        spacing: 12
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "Nenhuma aba aberta"; font.pixelSize: 20; font.weight: Font.DemiBold; color: root.fg }
                        Btn { anchors.horizontalCenter: parent.horizontalCenter; primary: true; text: "Ir para os perfis"; onClicked: root.page = 0 }
                    }
                }
            }
        }
    }

    // ---- permissões por site ----
    property var permQueue: []
    property var permCurrent: null
    function permLabel(t) { return backend.permissionLabel(t) }
    function askPermission(pid, perm) {
        permQueue = permQueue.concat([{ pid: pid, perm: perm }])
        if (!permCurrent) nextPermission()
    }
    function nextPermission() {
        if (!permQueue.length) { permCurrent = null; return }
        permCurrent = permQueue[0]
        permQueue = permQueue.slice(1)
        permDialog.open()
    }

    // ---- menus ----
    // ---- ações de menus/diálogos usadas pelas páginas em qml/ ----
    function showRowMenu(pid, pname) { rowMenu.pid = pid; rowMenu.pname = pname; rowMenu.popup() }
    function showFolderMenu(name) { folderMenu.fname = name; folderMenu.popup() }
    function showTabMenu(i) { tabMenu.ti = i; tabMenu.popup() }
    function showWebMenu(v, link, sel, editable) {
        webMenu.wv = v; webMenu.link = link; webMenu.sel = sel; webMenu.editable = editable
        webMenu.popup()
    }
    function showMoveMenu() { moveMenu.popup() }
    function openFolderDialog() { folderField.text = ""; folderDialog.open() }
    function openBulkTagDialog() { bulkTagField.text = ""; bulkTagDialog.open() }
    function askBulkDelete() { bulkConfirm.open() }

    Menu {
        id: rowMenu
        background: Rectangle { implicitWidth: 210; color: "#ffffff"; radius: 8; border.color: root.line }
        padding: 4
        objectName: "rowMenu"
        property string pid: ""
        property string pname: ""
        MenuItem { text: "Abrir nova aba"; onTriggered: { root.openTab(rowMenu.pid); root.page = 1 } }
        MenuItem { text: "Editar perfil"; onTriggered: root.openProfileDialog(rowMenu.pid) }
        MenuItem { text: "Excluir perfil e dados…"; onTriggered: { confirm.pid = rowMenu.pid; confirm.pname = rowMenu.pname; confirm.open() } }
    }
    Menu {
        id: tabMenu
        background: Rectangle { implicitWidth: 210; color: "#ffffff"; radius: 8; border.color: root.line }
        padding: 4
        objectName: "tabMenu"
        property int ti: -1
        readonly property string pid: ti >= 0 && ti < tabs.count ? tabs.get(ti).profileId : ""
        MenuItem { text: "Recarregar"; onTriggered: root.reloadTab(tabMenu.ti) }
        MenuItem { text: "Nova aba deste perfil"; onTriggered: { root.current = tabMenu.ti; root.newTabInCurrent() } }
        MenuSeparator {}
        MenuItem { text: "Editar perfil"; enabled: tabMenu.pid !== ""; onTriggered: root.openProfileDialog(tabMenu.pid) }
        MenuSeparator {}
        MenuItem { text: "Fechar aba"; onTriggered: root.closeTab(tabMenu.ti) }
        MenuItem { text: "Fechar as outras abas"; enabled: tabs.count > 1; onTriggered: root.closeOtherTabs(tabMenu.ti) }
    }
    Menu {
        id: webMenu
        background: Rectangle { implicitWidth: 210; color: "#ffffff"; radius: 8; border.color: root.line }
        padding: 4
        objectName: "webMenu"
        property var wv: null
        property string link: ""
        property string sel: ""
        property bool editable: false
        MenuItem { text: "Voltar"; enabled: !!webMenu.wv && webMenu.wv.canGoBack; onTriggered: webMenu.wv.goBack() }
        MenuItem { text: "Avançar"; enabled: !!webMenu.wv && webMenu.wv.canGoForward; onTriggered: webMenu.wv.goForward() }
        MenuItem { text: "Recarregar"; onTriggered: webMenu.wv.reload() }
        MenuSeparator { visible: webMenu.link !== "" }
        MenuItem {
            text: "Abrir link em nova aba"; visible: webMenu.link !== ""; height: visible ? implicitHeight : 0
            onTriggered: root.openTab(root.currentProfileId(), webMenu.link)
        }
        MenuItem {
            text: "Copiar endereço do link"; visible: webMenu.link !== ""; height: visible ? implicitHeight : 0
            onTriggered: webMenu.wv.triggerWebAction(WebEngineView.CopyLinkToClipboard)
        }
        MenuSeparator {}
        MenuItem { text: "Recortar"; visible: webMenu.editable; height: visible ? implicitHeight : 0; enabled: webMenu.sel !== ""; onTriggered: webMenu.wv.triggerWebAction(WebEngineView.Cut) }
        MenuItem { text: "Copiar"; enabled: webMenu.sel !== ""; onTriggered: webMenu.wv.triggerWebAction(WebEngineView.Copy) }
        MenuItem { text: "Colar"; visible: webMenu.editable; height: visible ? implicitHeight : 0; onTriggered: webMenu.wv.triggerWebAction(WebEngineView.Paste) }
        MenuItem { text: "Selecionar tudo"; onTriggered: webMenu.wv.triggerWebAction(WebEngineView.SelectAll) }
    }
    Menu {
        id: moveMenu
        background: Rectangle { implicitWidth: 210; color: "#ffffff"; radius: 8; border.color: root.line }
        padding: 4
        Instantiator {
            model: root.moveChoices
            delegate: MenuItem { text: modelData.label; onTriggered: root.bulkMove(modelData.name) }
            onObjectAdded: function (index, object) { moveMenu.insertItem(index, object) }
            onObjectRemoved: function (index, object) { moveMenu.removeItem(object) }
        }
    }
    Menu {
        id: folderMenu
        background: Rectangle { implicitWidth: 210; color: "#ffffff"; radius: 8; border.color: root.line }
        padding: 4
        property string fname: ""
        MenuItem { text: "Excluir pasta (mantém os perfis)"; onTriggered: root.removeFolder(folderMenu.fname) }
    }

    // ---- diálogos ----
    Dlg {
        id: confirm
        property string pid: ""
        property string pname: ""
        title: "Excluir perfil"
        okText: "Excluir"
        Label { text: "Excluir “" + confirm.pname + "” e apagar login, cookies e cache?\nIsso não pode ser desfeito."; color: root.fg; font.pixelSize: 13 }
        onAccepted: root.removeProfile(pid)
    }

    Dlg {
        id: bulkConfirm
        title: "Excluir perfis"
        okText: "Excluir"
        Label { text: "Excluir " + root.selCount + (root.selCount === 1 ? " perfil" : " perfis") + " e apagar login, cookies e cache de cada um?\nIsso não pode ser desfeito."; color: root.fg; font.pixelSize: 13 }
        onAccepted: root.bulkDelete()
    }
    Dlg {
        id: bulkTagDialog
        title: "Adicionar tag"
        width: 340
        okText: "Adicionar"
        Field { id: bulkTagField; width: parent.width; placeholderText: "Nome da tag"; onAccepted: bulkTagDialog.accept() }
        onAccepted: root.bulkTag(bulkTagField.text)
        onOpened: bulkTagField.forceActiveFocus()
    }
    Dlg {
        id: folderDialog
        title: "Nova pasta"
        okText: "Criar"
        width: 340
        Field { id: folderField; width: parent.width; placeholderText: "Nome da pasta"; onAccepted: folderDialog.accept() }
        onAccepted: root.addFolder(folderField.text)
        onOpened: folderField.forceActiveFocus()
    }

    Dlg {
        id: permDialog
        title: "Permissão solicitada"
        width: 420
        okText: "Permitir"; cancelText: "Negar"
        closePolicy: Popup.NoAutoClose
        property bool answered: false
        onAboutToShow: answered = false
        onAccepted: { answered = true; if (root.permCurrent) root.permCurrent.perm.grant() }
        onRejected: { answered = true; if (root.permCurrent) root.permCurrent.perm.deny() }
        onClosed: { if (!answered && root.permCurrent) root.permCurrent.perm.deny(); root.permCurrent = null; root.nextPermission() }
        Label {
            width: parent.width; wrapMode: Text.WordWrap; color: root.fg; font.pixelSize: 13
            text: root.permCurrent
                ? "Conta “" + root.nameOf(root.permCurrent.pid) + "”\n\n" + root.permCurrent.perm.origin + "\nquer " + root.permLabel(root.permCurrent.perm.permissionType) + "."
                : ""
        }
    }

    property string editId: ""
    function openProfileDialog(id) {
        editId = id
        if (id) {
            const p = profiles.get(profileIndex(id))
            nameField.text = p.name; descField.text = p.description; tagsField.text = p.tags
            homeField.text = p.home === defaultHome ? "" : p.home
            engineBox.currentIndex = p.engine === "chrome" ? 0 : 1
            proxyField.text = p.proxy || ""
            chosenColor = p.color
            folderBox.currentIndex = Math.max(0, folderBox.find(p.folder))
        } else {
            nameField.text = ""; descField.text = ""; tagsField.text = ""; homeField.text = ""
            engineBox.currentIndex = chromeHost.hasChrome() ? 0 : 1
            proxyField.text = ""
            chosenColor = swatches[profiles.count % swatches.length]
            folderBox.currentIndex = Math.max(0, folderBox.find(folderFilter))
        }
        profileDialog.open()
    }

    Dlg {
        id: profileDialog
        title: root.editId ? "Editar perfil" : "Criar perfil"
        okText: root.editId ? "Salvar" : "Criar"
        width: 440
        onAccepted: root.saveProfile(root.editId, {
            name: nameField.text.trim() || "Conta", description: descField.text.trim(),
            folder: folderBox.currentIndex > 0 ? folderBox.currentText : "",
            tags: root.tagList(tagsField.text).join(","), color: root.chosenColor,
            home: root.normalize(homeField.text || root.defaultHome),
            engine: engineBox.currentIndex === 0 ? "chrome" : "leve", proxy: proxyField.text.trim() })
        ColumnLayout {
            width: parent.width
            spacing: 8
            Label { text: "Nome"; color: root.dim; font.pixelSize: 12 }
            Field { id: nameField; Layout.fillWidth: true; placeholderText: "Ex.: Loja, Pessoal, Cliente A" }
            Label { text: "Descrição"; color: root.dim; font.pixelSize: 12 }
            Field { id: descField; Layout.fillWidth: true; placeholderText: "Anotações sobre esta conta (sem senhas)" }
            RowLayout {
                Layout.fillWidth: true; spacing: 10
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 8
                    Label { text: "Pasta"; color: root.dim; font.pixelSize: 12 }
                    ComboBox {
                        id: folderBox
                        Layout.fillWidth: true
                        model: { const a = ["Sem pasta"]; for (let i = 0; i < folders.count; i++) a.push(folders.get(i).name); return a }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 8
                    Label { text: "Tags (separadas por vírgula)"; color: root.dim; font.pixelSize: 12 }
                    Field { id: tagsField; Layout.fillWidth: true; placeholderText: "loja, vendas" }
                }
            }
            Label { text: "Motor"; color: root.dim; font.pixelSize: 12 }
            ComboBox {
                id: engineBox
                Layout.fillWidth: true
                model: ["Chrome (completo: vídeo, extensões, proxy)", "Leve (embutido, sem vídeo H.264)"]
            }
            Label { visible: engineBox.currentIndex === 0; text: "Proxy do Chrome (opcional)"; color: root.dim; font.pixelSize: 12 }
            Field { id: proxyField; visible: engineBox.currentIndex === 0; Layout.fillWidth: true; placeholderText: "http://host:porta  ou  socks5://host:porta" }
            Label { text: "Página inicial (opcional)"; color: root.dim; font.pixelSize: 12 }
            Field { id: homeField; Layout.fillWidth: true; placeholderText: root.defaultHome }
            Label { text: "Cor"; color: root.dim; font.pixelSize: 12 }
            Row {
                spacing: 8
                Repeater {
                    model: root.swatches
                    delegate: Rectangle {
                        width: 26; height: 26; radius: 13; color: modelData
                        border.width: root.chosenColor === modelData ? 3 : 0; border.color: "#1f2329"
                        TapHandler { onTapped: root.chosenColor = modelData }
                    }
                }
            }
        }
    }
}
