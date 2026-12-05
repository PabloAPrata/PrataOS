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
| BL-001 | Ícone inválido no painel e notificação de pasta de aplicativos desconhecida após primeiro login | bug | P2 | corrigido | virtual | primeiro login pós-instalação |

## Entradas

### BL-001 — Ícone inválido no painel e notificação de pasta de aplicativos desconhecida após primeiro login

- **Categoria:** bug
- **Status:** corrigido no commit `97ea0ec`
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
  O painel do Core inicia sem o atalho inválido. Quando o Discover está
  instalado, o atalho existente continua disponível.
- **Resultado atual:**
  Ícone inválido na barra; ao clicar, notificação "Pasta de aplicativos
  desconhecida" (ícone de erro).
- **Evidência:** captura de tela anexada à conversa (notificação do Plasma
  com o texto "Notificações do sistema / Pasta de aplicativos desconhecida").
- **Causa:** o Plasma 6.7.6 inclui `org.kde.discover.desktop` nos atalhos
  padrão do Gerenciador de Tarefas. A ISO Core não inclui o Discover.
- **Correção:** o Stage 4 instala um script de atualização do Plasma
  que remove somente esse atalho dos painéis quando o aplicativo está
  ausente, inclusive no primeiro login.
- **Validação:** o teste isolado cobriu o painel padrão, atalhos
  personalizados, execução repetida e o caso com Discover instalado.
  O primeiro login com a ISO reconstruída ainda precisa ser verificado
  na Testing VM. O perfil físico (K2) também segue pendente.

<!-- Copiar o bloco acima para BL-002, BL-003, ... e atualizar a tabela de resumo -->
