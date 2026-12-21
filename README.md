# OpusBrowser

Navegador multi-conta em Qt Quick. Uma janela, várias contas; cada conta é um perfil isolado
(cookies, login, cache e storage próprios). Cada perfil escolhe o **motor**:

| Motor | O que é | Vídeo H.264 (Instagram/Facebook) | Extensões | Proxy por perfil |
|---|---|---|---|---|
| **Chrome** (padrão) | Google Chrome real, uma instância por perfil, embutida na nossa janela via XWayland | sim | sim | sim |
| **Leve** | QtWebEngine embutido; abas de contas diferentes misturadas na mesma faixa | **não** | não | não |

## Requisitos
- Google Chrome instalado (ou chromium), `xdotool`, sessão com XWayland/X11 (o `run.sh` força o modo X11).
- `python3 -m venv .venv && .venv/bin/pip install -r requirements.txt`

## Rodar
    ./run.sh

Interface: tema claro, trilho lateral de ícones, abas de pastas, tabela de perfis (título, motor, descrição,
pasta, tags) com botão ▶ para abrir cada perfil. Marque vários perfis para mover de pasta, adicionar tag
ou excluir em lote. Perfil rápido = temporário (motor leve), some ao fechar as abas.

Perfil Chrome: aparece como UMA aba nossa; as abas de verdade ficam dentro do Chrome (ele tem a barra de
endereço dele). O botão ＋ abre aba nova dentro do Chrome. Fechar a aba nossa fecha o Chrome daquele perfil.
O Chrome fica integrado ao app: sem moldura própria (sem cantos, sombra nem botão de fechar), tema claro e
cores tingidas com a cor do perfil (aplicado ao abrir o Chrome; mude a cor no perfil e reabra para atualizar).
Menus e diálogos escondem o Chrome enquanto estão abertos (a janela do Chrome é nativa e ficaria por cima).

Botão direito: na aba (recarregar, nova aba, editar perfil, fechar, fechar outras), na linha de perfil, na pasta e,
no motor Leve, dentro da página (voltar, recarregar, link, copiar/colar). No Chrome vale o menu do próprio Chrome.

Atalhos: Ctrl+T nova aba · Ctrl+W fechar · Ctrl+L endereço (motor leve) · Ctrl+R recarregar · Ctrl+Tab alternar.

## Estrutura

```
main.py                 entrada: monta o app Qt e carrega o QML
opus/
  config.py             constantes (regex de id/proxy, nomes das permissões)
  backend.py            perfis salvos em disco, rótulos de permissão, limpeza de dados
  chrome_profile.py     args do Chrome, preferências (tema/sessão), leitura da sessão (sem Qt, testado)
  chrome_host.py        lança um Chrome/Chromium por perfil e embute a janela dele via X11/XWayland
  tabs_bridge.py        ponte WebSocket local com a extensão de abas (Chromium)
  extension/            extensão 'OpusBrowser Abas' (manifest + background.js)
Main.qml                janela principal: estado, página do navegador (abas, Chrome/web views), menus e diálogos
qml/                    Theme (cores), Util.js (funções puras), Rail (trilho lateral), ProfilesPage (tabela de perfis)
                        e componentes: Btn, Chip, Check, Field, Dlg
tests/                  testes da lógica pura
```

Testes: `.venv/bin/python -m unittest discover -s tests`

## Ao reabrir um perfil Chrome

O Chrome restaura as abas da última vez. Se o perfil tem uma página inicial (ex.: Instagram) e ela
ainda não está entre as abas restauradas, ela abre como uma aba nova junto com as antigas.

## Navegador dos perfis: Chromium (novo) ou Chrome (antigo)

- **Perfil novo** usa o **Chromium** do Fedora (`chromium-browser`): toca H.264/AAC pelo ffmpeg do sistema e aceita a
  extensão de abas. Precisa do `ffmpeg-libs` completo do RPM Fusion instalado.
- **Perfil que já existia** continua no **Google Chrome**: o login fica cifrado com a chave de cada navegador, então
  trocar o motor desloga. A escolha fica gravada em `<perfil>/.opus-engine`.
- Código: `ChromeHost._pick_binary`. Os dois ficam embutidos na janela do app do mesmo jeito.

## Barra superior escondida

Nas abas Chrome/Chromium a barra de abas e endereço do navegador fica escondida (a janela é recortada) e o app mostra a dele.

**Com Chromium (extensão `opus/extension`, "OpusBrowser Abas")**: faixa com as abas internas reais, voltar, avançar,
recarregar, nova aba, fechar, e o campo de endereço mostra a URL ao vivo e **navega na própria aba**. A extensão só tem a
permissão `tabs` (sem acesso às páginas) e conversa com o app por WebSocket em 127.0.0.1 com um token por perfil
(`opus/tabs_bridge.py`); conexões sem o token certo ou vindas de páginas web são derrubadas. Não usa teclado: funciona
sem foco nem clique.

**Com Chrome (perfis antigos)**: sem extensão (o Chrome oficial não carrega extensão por linha de comando). Os botões
enviam atalhos de teclado de uma lista fixa (`ChromeHost.SHORTCUTS`) e só funcionam depois de você clicar uma vez na
página; o endereço mostra a URL lida do arquivo de sessão (~3 s de atraso) e Enter abre em aba nova.

O botão ▾ mostra a barra do próprio navegador de volta (extensões, cadeado, permissões).

## Ao fechar o app

Os Chromes são fechados (SIGTERM, espera até 6 s, depois kill). Também fecham se o app cair ou levar `kill -9`.

## Regras de uso (Meta e outras redes)
Análise completa em [docs/LEGALIDADE.md](docs/LEGALIDADE.md).
- Uso **manual**. Sem bots, automação, scraping ou ações em massa.
- **Sem spoof** de fingerprint, user-agent ou hardware: cada navegador se identifica como é.
- Use só contas **suas** ou que você está autorizado a operar. Contas pessoais duplicadas/falsas
  violam os termos da Meta com qualquer navegador.
- Para páginas e anúncios de clientes, use Meta Business Suite / Gerenciador de Negócios.
- Proxy (opcional, só motor Chrome) serve para quem acessa de redes diferentes; não substitui as regras acima.
- Motor leve: câmera, microfone, localização e notificações são perguntados por site (Permitir/Negar).
- As abas abertas voltam ao reabrir; só a aba atual carrega, as outras carregam ao clicar.
