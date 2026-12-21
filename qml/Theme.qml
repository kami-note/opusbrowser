pragma Singleton
import QtQuick

// Tema claro do OpusBrowser (cores únicas do app).
QtObject {
    readonly property color fg: "#1f2329"
    readonly property color dim: "#8b9099"
    readonly property color line: "#e9ebef"
    readonly property color soft: "#f6f7f9"
    readonly property color accent: "#1a7cf0"
    readonly property color accentSoft: "#e8f2ff"
    readonly property color danger: "#e5484d"
    readonly property var swatches: ["#1a7cf0", "#e5484d", "#16a34a", "#f59e0b", "#8b5cf6", "#06b6d4", "#f97316", "#64748b"]
    // fundo, borda, texto das tags
    readonly property var tagStyles: [
        ["#fff4e5", "#ffd8a8", "#b45309"], ["#e8f4ff", "#b6dbff", "#0b5cad"], ["#f3ecff", "#d9c6ff", "#6d3fc4"],
        ["#e9f9e4", "#b8e8a8", "#2d7a1b"], ["#ffeceb", "#ffc2bf", "#b4261f"]
    ]
}
