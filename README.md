<div align="center">

<img src="assets/icon.svg" width="96" alt="OpusBrowser">

# OpusBrowser

**Um navegador, várias contas. Cada conta no seu perfil isolado.**

Gerencie perfis de login separados em uma única janela, com o Chrome real embutido quando você precisa de vídeo, extensões e proxy.

[![Linux](https://img.shields.io/badge/Linux-x86__64-1a7cf0?logo=linux&logoColor=white)](https://github.com/kami-note/opusbrowser/releases/latest)
[![Qt Quick](https://img.shields.io/badge/Qt_Quick-PySide6-41cd52?logo=qt&logoColor=white)](https://doc.qt.io/qtforpython-6/)
[![Python](https://img.shields.io/badge/Python-3.12+-3776ab?logo=python&logoColor=white)](https://www.python.org/)
[![Uso](https://img.shields.io/badge/uso-manual%20%C2%B7%20sem%20automa%C3%A7%C3%A3o-16a34a)](#-uso-responsável)

[**⬇ Baixar para Linux**](https://github.com/kami-note/opusbrowser/releases/latest/download/opusbrowser-linux-x86_64.tar.gz) · [Como instalar](#-instalação) · [Uso responsável](#-uso-responsável) · [Legalidade](docs/LEGALIDADE.md)

<br>

<img src="docs/img/perfis.png" width="900" alt="Lista de perfis do OpusBrowser">

</div>

<br>

## ✨ O que ele faz

| | |
|---|---|
| 🗂️ **Perfis isolados** | Cada conta tem cookies, login, cache e storage próprios. Nada se mistura entre perfis. |
| 🧭 **Dois motores por perfil** | **Chrome/Chromium** real, embutido na janela (vídeo H.264, extensões, proxy) ou **Leve** (QtWebEngine, rápido e econômico). |
| 📁 **Pastas e tags** | Organize dezenas de contas por cliente, marca ou projeto. Busca por nome, filtro por pasta e por tag. |
| ✅ **Ações em lote** | Marque vários perfis para mover de pasta, adicionar tag ou excluir de uma vez. |
| ⚡ **Perfil rápido** | Um perfil temporário no motor Leve que some ao fechar as abas. Nada vai para o disco. |
| 🖱️ **Botão direito** | Menus de contexto nas abas, nas linhas de perfil, nas pastas e dentro das páginas. |
| 🔁 **Sessão restaurada** | Ao reabrir, as abas voltam do jeito que estavam. Só a aba atual carrega, as outras carregam ao clicar. |
| 🔌 **Proxy por perfil** | Opcional, só no motor Chrome. Para quem acessa de redes diferentes. |
| 🔒 **Sem rastros** | Sem telemetria. Tudo fica no seu computador. |

<br>

## 🖼️ Telas

<table>
<tr>
<td width="50%"><b>Menu do perfil</b> (botão direito na linha)<br><br><img src="docs/img/menu-perfil.png" alt="Menu de contexto do perfil"></td>
<td width="50%"><b>Navegador com abas</b><br><br><img src="docs/img/navegador.png" alt="Aba aberta no navegador"></td>
</tr>
<tr>
<td colspan="2"><b>Menu da aba</b> (botão direito na aba): recarregar, nova aba do mesmo perfil, editar perfil, fechar e fechar as outras<br><br><img src="docs/img/menu-aba.png" alt="Menu de contexto da aba"></td>
</tr>
</table>

> Os prints usam perfis fictícios, gerados por [`tools/capturar_telas.py`](tools/capturar_telas.py).

<br>

## 📦 Instalação

### Opção 1 · Pacote pronto para Linux (recomendado)

Não precisa instalar Python nem Qt. O pacote já traz tudo (≈ 240 MB compactado).

```bash
curl -LO https://github.com/kami-note/opusbrowser/releases/latest/download/opusbrowser-linux-x86_64.tar.gz
tar -xzf opusbrowser-linux-x86_64.tar.gz
cd opusbrowser
./instalar.sh        # cria o atalho no menu de aplicativos (opcional)
./opusbrowser        # ou rode direto
```

Para desinstalar o atalho: `./instalar.sh --remove`.

**Precisa estar instalado no sistema:**

| Item | Para quê |
|---|---|
| **Chromium** (`chromium-browser`/`chromium`) ou **Google Chrome** | Perfis do motor Chrome. O motor Leve funciona sem eles. |
| `xdotool` | Atalhos de teclado nos perfis Chrome. |
| Sessão **X11 ou XWayland** | O Chrome é embutido na janela via X11. No Wayland puro, o app abre via XWayland. |
| `ffmpeg-libs` completo (no Fedora, do RPM Fusion) | Tocar vídeo H.264/AAC (Instagram, Facebook) no Chromium. |

### Opção 2 · A partir do código

```bash
git clone https://github.com/kami-note/opusbrowser.git
cd opusbrowser
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
./run.sh
./packaging/install.sh   # atalho no menu (opcional)
```

<br>

## 🚀 Como usar

1. Clique em **Criar perfil**, dê um nome, escolha cor, pasta, tags e o motor.
2. Aperte **▶** na linha do perfil para abrir a conta.
3. Use as **pastas** (abas no topo) e as **tags** para organizar. A busca filtra por nome ou ID.
4. **Botão direito** em qualquer lugar abre as ações do contexto.

**Atalhos:** `Ctrl+T` nova aba · `Ctrl+W` fechar · `Ctrl+L` endereço (motor Leve) · `Ctrl+R` recarregar · `Ctrl+Tab` alternar abas.

<br>

## 🧭 Os dois motores

| | **Chrome / Chromium** (padrão) | **Leve** |
|---|---|---|
| O que é | Navegador real, uma instância por perfil, embutida na janela via XWayland | QtWebEngine dentro do app |
| Vídeo H.264 (Instagram, Facebook) | ✅ | ❌ |
| Extensões | ✅ | ❌ |
| Proxy por perfil | ✅ | ❌ |
| Consumo de memória | maior | menor |
| Abas | Barra do app (com o Chromium) | Abas de contas diferentes na mesma faixa |

- **Perfil novo** usa o **Chromium**, que toca H.264/AAC pelo ffmpeg do sistema e aceita a extensão de abas.
- **Perfil antigo** continua no **Google Chrome**: o login fica cifrado com a chave de cada navegador, então trocar o motor desloga.
- A barra do navegador fica escondida e o app mostra a dele. Com o Chromium, a extensão `OpusBrowser Abas` mostra as abas reais, voltar, avançar, recarregar e o endereço, e tem só a permissão `tabs`. Ela conversa com o app por WebSocket em `127.0.0.1`, com um token aleatório por perfil.
- O botão **▾** traz de volta a barra do próprio navegador (extensões, cadeado, permissões).

<br>

## ⚖️ Uso responsável

O OpusBrowser é um navegador comum com perfis separados. Ele **não** burla login, não falsifica fingerprint e não automatiza nada.

- ✅ Uso **manual**, com contas **suas** ou que você está **autorizado** a operar.
- ❌ Sem bots, scraping, automação ou ações em massa.
- ❌ Sem spoof de fingerprint, user-agent ou hardware: cada navegador se identifica como é.
- ❌ Contas falsas ou duplicadas pessoais violam os termos da Meta com qualquer navegador.
- 💼 Para páginas e anúncios de clientes, use o **Meta Business Suite / Gerenciador de Negócios**.

Veja a análise completa, com fontes e dicas para reduzir o risco de bloqueio, em [**docs/LEGALIDADE.md**](docs/LEGALIDADE.md). Não é aconselhamento jurídico.

<br>

## 🛠️ Desenvolvimento

```bash
.venv/bin/python -m unittest discover -s tests     # testes da lógica pura
.venv/bin/pyside6-qmllint Main.qml qml/*.qml       # lint do QML
QT_QPA_PLATFORM=offscreen .venv/bin/python tools/capturar_telas.py docs/img   # refaz os prints
./packaging/build_linux.sh                         # gera dist/opusbrowser-linux-x86_64.tar.gz (precisa do uv)
```

```
main.py                 entrada: monta o app Qt e carrega o QML
Main.qml                janela principal: estado, navegador (abas), menus e diálogos
qml/                    Theme, Util.js, Rail (trilho lateral), ProfilesPage e componentes (Btn, Chip, Check, Field, Dlg)
opus/
  config.py             constantes
  backend.py            perfis em disco, rótulos de permissão, limpeza de dados
  chrome_profile.py     args e preferências do Chrome, leitura da sessão (sem Qt, testado)
  chrome_host.py        lança um Chrome/Chromium por perfil e embute a janela via X11/XWayland
  tabs_bridge.py        ponte WebSocket local com a extensão de abas
  extension/            extensão "OpusBrowser Abas"
packaging/              install.sh (atalho no menu) e build_linux.sh (pacote autônomo)
tools/                  capturar_telas.py (prints com dados fictícios)
tests/                  testes da lógica pura
```

**Pilha:** Python · PySide6 (Qt Quick/QML, QtWebEngine) · python-xlib · Chromium/Chrome.

Ao fechar o app, os Chromes são encerrados (SIGTERM, espera até 6 s, depois kill). Eles também fecham se o app cair.

<br>

<div align="center">
<sub>Feito com Qt Quick. Use só com contas que são suas ou que você tem autorização para operar.</sub>
</div>
