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
| BL-002 | Autorização adicional no Live | UI/UX | P1 | em análise | virtual | confirmação |
| BL-003 | dosfstools na composição permanente | bug | P0 | em análise | virtual | build Live |
| BL-004 | Permissões Btrfs e regressão da configuração | bug | P0 | em análise | virtual | configure |
| BL-005 | Tela de login e identidade visual | UI/UX | P2 | aberto | virtual/physical | login/desktop |
| BL-006 | Persistência do teclado instalado e bloqueio Live | bug | P1 | em análise | virtual | live/login |
| BL-007 | Mensagens de falha do executor | UI/UX | P2 | aberto | virtual | execução |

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

### BL-002 — Autorização adicional no Live
- **Status:** em análise; P1; virtual/K0; confirmação de instalação. O diálogo Polkit pede a senha root da sessão Live, distinta da conta de destino. Operador solicitou eliminar essa etapa na release. Proposta: autoridade restrita a instalação local explicitamente confirmada, sem elevar UI, sem desabilitar Polkit globalmente, sem senha de QA distribuída. Definir ameaça de processos do mesmo UID e testar recusas antes de aprovar.

### BL-003 — dosfstools na composição permanente
- **Status:** em análise; P0; virtual/K0; build Live. E5 falhou com `storage_failed` e `mkfs.fat` ausente. E6 integra o binário verificado e a checagem de ferramentas; instalação passou. Falta incluir pacote e checagens no pipeline oficial/reproduzível e registrar procedência. A política para a v1.0 exige NTFS (leitura/escrita via NTFS3), FAT32 (VFAT + dosfstools) e exFAT (driver nativo + exfatprogs) em Core e Full. Patch proposto: configuração explícita nos kernels K1/K2, inclusão dos dois pacotes no Stage4 e validação obrigatória de mkfs/fsck no build e arquivo final. Não exigir NTFS-3G para montagem NTFS. K1 homologado já contém NTFS3 e monta a ESP FAT32; ferramentas FAT32/exFAT ausentes no artefato anterior. Aguardar novo build e testes de leitura/escrita com mídia descartável, sem forçar volumes NTFS hibernados/sujos. Sem commit de correção informado.

### BL-004 — Permissões Btrfs e regressão da configuração
- **Status:** em análise; P0; virtual/K0→K1. E5 apresentou `configuration_failed` e @home 0700 root:root; E6 corrigiu modos de diretórios/subvolumes e a instalação/login passaram. Manter regressão no pipeline e referenciar commit quando existir; não reabrir 02.8 por padrão.

### BL-005 — Tela de login e identidade visual
- **Status:** identidade visual integrada, com homologação pendente em K1/K2. O greeter usa Breeze com Xenon 2 e o boot normal usa o anel metálico em Plymouth. Avaliar separadamente o nome completo truncado no greeter. Verificar acessibilidade, login funcional e regressão visual em 1.0.4/1.0.5. [Desktop e login](plasma-desktop-prataos-v1.0.md) · [Boot gráfico](boot-splash-prataos-v1.0.md).

### BL-006 — Persistência do teclado e bloqueio Live
- **Status:** em análise; P1; virtual/K0/K1. E5/E6 demonstraram seleção EUA Internacional e digitação de “Coração”; atalhos e conversão GB observados. Configuração de suspensão/bloqueio integrada, mas ensaio de inatividade e persistência de teclado no login/sessão instalada não registrados. Validar antes da release.

### BL-007 — Mensagens de falha do executor
- **Status:** aberto; P2; virtual/K0. `storage_failed` e `configuration_failed` não identificavam a suboperação na UI; stderr é suprimido por segurança. Propor diagnósticos sanitizados por etapa, sem credenciais, e distinguir recusa sem escrita de estado parcialmente modificado. Testar mensagens e recuperação.

Evidências e histórico de BL-002–007: [homologação Core 02.8](homologacao-core-02.8.md). Os estados não usam `corrigido` sem referência de commit/PR, conforme regra do backlog; isso não invalida os ensaios E6.
