.pragma library

// Funções puras (sem estado do app).

function tagList(csv) { return (csv || "").split(",").map(s => s.trim()).filter(s => s.length) }

function tagStyle(t, styles) {
    let h = 0
    for (let i = 0; i < t.length; i++) h = (h * 31 + t.charCodeAt(i)) >>> 0
    return styles[h % styles.length]
}

function ago(ms) {
    if (!ms) return "nunca"
    const m = Math.floor((Date.now() - ms) / 60000)
    if (m < 1) return "agora há pouco"
    if (m < 60) return "há " + m + " min"
    if (m < 1440) return "há " + Math.floor(m / 60) + " h"
    return "há " + Math.floor(m / 1440) + " d"
}

// Texto da barra de endereço -> URL (endereço, ou busca se não parecer um).
function normalize(s) {
    s = s.trim()
    if (!s) return "about:blank"
    if (/^https?:\/\//i.test(s)) return s
    if (/^[\w-]+(\.[\w-]+)+(:\d+)?(\/.*)?$/.test(s)) return "https://" + s
    return "https://duckduckgo.com/?q=" + encodeURIComponent(s)
}
