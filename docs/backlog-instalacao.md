# Backlog de instalação

Registro de problemas encontrados durante a instalação e uso do sistema,
para correção no projeto antes da geração da ISO.

Cobre duas categorias:

- **Bug** — falha de comportamento: o sistema não faz o que deveria.
- **UI/UX** — problema de interface e experiência: aparência, usabilidade,
  acessibilidade, fluxo de uso (Plasma, atalhos, notificações, painéis, etc.).

## Como usar

- Cada item recebe um identificador `BL-NNN` (sequencial, sem reutilização).
- Status: `aberto` | `em análise` | `corrigido` | `descartado`.
- Prioridade: `P0` (bloqueia instalação/boot) | `P1` (funcionalidade quebrada) | `P2` (defeito cosmético/menor) | `P3` (melhoria/desejável).
- Registrar sempre: ambiente (perfil `virtual`/`physical`), kernel, fase da instalação/uso e evidência (log, captura de tela, mensagem de erro).
- Itens `corrigido` devem referenciar o commit/PR da correção.

## Resumo

| ID | Título | Categoria | Prioridade | Status | Perfil | Fase |
| --- | --- | --- | --- | --- | --- | --- |
| BL-001 | Ícone inválido no painel e notificação de pasta de aplicativos desconhecida após primeiro login | bug | P2 | aberto | virtual | primeiro login pós-instalação |

## Entradas

### BL-001 — Ícone inválido no painel e notificação de pasta de aplicativos desconhecida após primeiro login

- **Categoria:** bug
- **Status:** aberto
- **Prioridade:** P2
- **Perfil:** virtual
- **Kernel:** K1
- **Fase:** primeiro login após a instalação
- **Descrição:**
  Após o primeiro login no sistema, um ícone inválido passa a ser exibido
  na barra de tarefas do Plasma. Ao clicar nesse ícone, é exibida a
  notificação do sistema "Pasta de aplicativos desconhecida", com um ícone
  de erro (cruz vermelha), indicando que o ícone referenciado não pode ser
  resolvido. O endereço do ícone exibido é `org.kde.discover.desktop`.
- **Passos para reproduzir:**
  1. Realizar a instalação do sistema (perfil virtual, kernel K1).
  2. Acessar o primeiro login após a instalação.
  3. Observar o painel: um ícone inválido aparece.
  4. Clicar no ícone.
- **Resultado esperado:**
  O ícone do Discover (ou do aplicativo correspondente) exibe corretamente
  a imagem adequada e, ao clicar, abre o aplicativo ou exibe uma ação
  válida, sem notificação de erro.
- **Resultado atual:**
  Ícone inválido na barra; ao clicar, notificação "Pasta de aplicativos
  desconhecida" (ícone de erro).
- **Evidência:** captura de tela anexada à conversa (notificação do Plasma
  com o texto "Notificações do sistema / Pasta de aplicativos desconhecida").
- **Notas:**
  - Causa provável: entrada `.desktop` do Discover (`org.kde.discover.desktop`)
    ausente, mal referenciada ou com ícone/categoria inválidos no Stage 4,
    fazendo o Plasma não resolver o ícone e a pasta de destino.
  - Investigar a presença e o conteúdo da entrada `.desktop`, o ícone
    referenciado e a categoria no Stage 4 antes da ISO.
  - Registrar se o mesmo comportamento ocorre no perfil físico (K2).

<!-- Copiar o bloco acima para BL-002, BL-003, ... e atualizar a tabela de resumo -->
