// OpusBrowser Abas: ponte entre as abas deste navegador e a barra do app (WebSocket local com token).
// Usa só a API chrome.tabs (permissão "tabs"). Sem content scripts, sem acesso a páginas, sem host permissions.
let cfg = null, ws = null, retry = 500, snapshotTimer = null, activeId = null;

async function loadCfg() {
  if (!cfg) cfg = await (await fetch(chrome.runtime.getURL("config.json"))).json();
  return cfg;
}

const isWeb = (u) => typeof u === "string" && /^https?:\/\//i.test(u);

async function snapshot() {
  snapshotTimer = null;
  if (!ws || ws.readyState !== WebSocket.OPEN) return;
  let win;
  try { win = await chrome.windows.getLastFocused({ windowTypes: ["normal"] }); } catch (e) { return; }
  const tabs = await chrome.tabs.query({ windowId: win.id });
  tabs.sort((a, b) => a.index - b.index);
  const act = tabs.find((t) => t.active);
  activeId = act ? act.id : null;
  ws.send(JSON.stringify({
    type: "tabs",
    tabs: tabs.slice(0, 60).map((t) => ({
      id: t.id, index: t.index, active: !!t.active,
      title: (t.title || "").slice(0, 200), url: (t.url || t.pendingUrl || "").slice(0, 2000),
      loading: t.status === "loading",
    })),
  }));
}
function scheduleSnapshot() { if (!snapshotTimer) snapshotTimer = setTimeout(snapshot, 120); }

async function onCommand(msg) {
  try {
    switch (msg.cmd) {
      case "activate": await chrome.tabs.update(msg.id, { active: true }); break;
      case "new": await chrome.tabs.create({ url: isWeb(msg.url) ? msg.url : undefined, active: true }); break;
      case "close": await chrome.tabs.remove(msg.id); break;
      case "back": await chrome.tabs.goBack(msg.id); break;
      case "forward": await chrome.tabs.goForward(msg.id); break;
      case "reload": await chrome.tabs.reload(msg.id); break;
      case "navigate": if (isWeb(msg.url)) await chrome.tabs.update(msg.id, { url: msg.url }); break;
    }
  } catch (e) { /* aba já fechou, sem histórico para voltar, etc. */ }
  scheduleSnapshot();
}

async function connect() {
  const c = await loadCfg();
  ws = new WebSocket(`ws://127.0.0.1:${c.port}/?pid=${encodeURIComponent(c.pid)}&token=${encodeURIComponent(c.token)}`);
  ws.onopen = () => { retry = 500; snapshot(); };
  ws.onmessage = (ev) => { try { onCommand(JSON.parse(ev.data)); } catch (e) {} };
  ws.onclose = () => { ws = null; setTimeout(connect, retry); retry = Math.min(retry * 2, 8000); };
  ws.onerror = () => { try { ws.close(); } catch (e) {} };
}

for (const ev of ["onCreated", "onRemoved", "onUpdated", "onActivated", "onMoved", "onAttached", "onDetached", "onReplaced"])
  chrome.tabs[ev].addListener(scheduleSnapshot);
chrome.windows.onFocusChanged.addListener(scheduleSnapshot);
// mantém o service worker vivo e o canal aberto
setInterval(() => { if (ws && ws.readyState === WebSocket.OPEN) ws.send('{"type":"ping"}'); }, 20000);
connect();
