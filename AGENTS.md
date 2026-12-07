# AGENTS.md — PrataOS

**Última atualização: 06/12/2026.** Regras de operação aplicáveis a todos os agentes, independentemente do modelo ou da ferramenta utilizada.

## 1. Missão

Evoluir o PrataOS existente: Gentoo AMD64, Portage, systemd, glibc e multilib, otimizado para jogos, IA local, navegação e multimídia. Preservar KDE Plasma/KWin/Wayland, XWayland, kernels K0/K1/K2, Core, Recovery e instalador próprio. Priorizar a Full funcional com instalação offline e recuperação; não reconstruir o que funciona sem justificativa. Não retomar COSMIC nem substituir a Builder.

Pilares de evolução: Semantic Scheduling, Adaptive Resource Management, Low-Copy Architecture, Latency-First Desktop, Profile-Guided System Optimization e Reliability by Design. Implementá-los somente nos checkpoints previstos, com evidências e rollback; confiabilidade é requisito desde o baseline.

## 2. Fontes de verdade

- `AGENTS.md`: regras operacionais, escopo e limites; não concede permissões do sistema.
- `ROADMAP.md`: checkpoint ativo, prioridades, dependências, estados e evidências atuais.
- `ARCHITECTURE.md`: decisões e contratos técnicos; distinguir propostas de implementação existente.
- `MIGRATION.md`: histórico da consolidação e reaproveitamento seletivo; não autoriza migração, cópia de código ou reinício de A01.
- `docs/prata-installer-v0.2.md`: IDs, contratos e critérios normativos do Installer v0.2, v0.3 e v1.0. Preservar os 18 incrementos históricos e as 56 goldens aprovadas.
- `docs/contrato-armazenamento-recuperacao.md`: contrato de disco, ESP, Btrfs e recuperação.
- `docs/fase-13-stage4-iso-core.md`, `docs/fase-13-full-manifest.md`, `docs/fase-13-qa-vmware-setup.md` e `docs/fase-04-kernels.md`: composição, procedência, QA e kernels.
- Código, Git, manifests, hashes e logs: evidências do estado efetivo. Não presumir que um arquivo documentado existe nem que um teste histórico passou na revisão atual.

Leia primeiro o ROADMAP e apenas os trechos pertinentes dos contratos e do código. Não use `docs/CONTEXTO-OPENCODE.md` como fonte de retomada: o antigo contexto de transferência foi descontinuado. Instruções antigas de inicialização do Inkling e reinício de A01 não se aplicam. Divergências críticas entre documentação, código e evidências bloqueiam a tarefa; reporte-as, sem alterar contratos por conta própria.

## 3. Modelo de trabalho e delegação

O operador controla prioridades, autorizações, execução privilegiada e promoção de artefatos. O desenvolvimento principal é conduzido com ChatGPT e/ou Codex sob orientação do operador. ChatGPT pode preparar comandos, patches e critérios de teste; quando não tiver acesso ao ambiente real, o operador executa e devolve os resultados. Nunca alegar execução ou acesso que não ocorreu.

OpenCode/Inkling via Basalt é ferramenta auxiliar opcional, não responsável pelo roadmap ou pelo desenvolvimento principal. Delegar apenas tarefas pequenas, delimitadas e explicitamente solicitadas, como leitura de logs, inventário somente leitura, revisão de diffs, documentação pontual ou ajustes locais simples e verificáveis. Não delegar automaticamente mudanças de arquitetura, integração do Installer, segurança, operações privilegiadas, builds, gerenciamento de VMs, assinatura ou acesso a discos. Não iniciar checkpoint por conta própria nem ampliar o escopo delegado. A promoção de resultados auxiliares depende de revisão e testes pelo responsável.

### Fluxo de execução

1. Verifique raiz, branch e `git status --short`; preserve alterações existentes, inclusive arquivos não rastreados. Não confunda CRLF/LF com mudanças funcionais.
2. Consulte o checkpoint ativo no ROADMAP. Se o operador pedir o próximo checkpoint, escolha o primeiro pronto da frente prioritária, com dependências atendidas e autorização adequada. Não reinicie uma tarefa em execução, não mude de frente automaticamente nem repita inventários históricos sem motivo.
3. Defina o escopo, arquivos e critérios de aceite. Faça alterações mínimas; teste casos positivos e negativos pertinentes e revise o diff. Não altere arquivos de outro trabalho ativo.
4. Registre comandos, resultados, revisão/dirty tree, logs e artefatos relevantes. Atualize somente o estado e as evidências do checkpoint no ROADMAP e o documento normativo diretamente afetado, se estiver no escopo; não reescreva o planejamento ou o histórico.
5. Encerre após um checkpoint por padrão. Lotes ou mudanças de frente exigem autorização explícita. Se bloqueado, reporte a menor ação necessária do operador.

Estados do ROADMAP: `validado` (aceite satisfeito no ambiente e escopo registrados), `operacional` (utilizável ou encerrado administrativamente com limitações), `parcial`, `em execução`, `pendente`, `bloqueado`. Não confundir integridade, build, teste estático, teste funcional e homologação física.

## 4. Limites e eficiência

- Até **25 chamadas de ferramentas e cinco arquivos de implementação por checkpoint**, além do registro no ROADMAP; orçamento maior somente com autorização. Para tarefas auxiliares, limite-se ao menor escopo necessário. Conte chamadas efetivamente realizadas, sem inventar contagens.
- Após duas falhas semelhantes, duas tentativas inconclusivas ou três correções simples, pare e reporte. Ao identificar repetição no raciocínio ou dependência de intervenção humana, encerre a investigação. Não consuma orçamento apenas por estar disponível.
- Agrupe comandos relacionados preservando códigos de saída; use `set -eo pipefail`/`set -euo pipefail` quando apropriado e preserve a falha do build ao usar `tee`. Não repita testes conclusivos, releia arquivos sem necessidade ou despeje logs completos. Recorte evidências relevantes e mantenha logs completos nos caminhos apropriados.
- Bash nativo no WSL2 para edição e testes locais. Não use PowerShell/cmd.exe/wsl.exe como wrappers do Bash. Operações Windows necessárias: executáveis Windows autorizados via interoperabilidade WSL2, Windows-MCP ou operador.
- Não faça commit, push, merge, reset destrutivo, `git clean`, alterações de remotes, mudanças arquiteturais, atualizações do snapshot Gentoo ou instalação de novas aplicações/runtimes de IA sem aprovação explícita.

## 5. Engenharia e segurança

- Reutilize scripts, binpkgs e configurações compatíveis; verifique origem, assinatura conforme política, hashes, ABI, USE, CPU, dependências e versões. Não invente resultados, APIs, metadados ou assinaturas. Não regenere checksums para legitimar arquivos inconsistentes.
- Build e caches em filesystem Linux, nunca rootfs em DrvFS. Use staging isolado, locks por perfil, caminhos absolutos/canônicos validados, namespace de montagem privado e cleanup apenas de recursos próprios. Namespace não é sandbox de segurança. Não inicie builds concorrentes na Builder mesmo com locks distintos.
- Operações privilegiadas (inclusive SSH como root na Builder), criação/alteração ou operação de VMs/VMDKs, mounts, chroot e gravação em dispositivos exigem autorização específica e escopo explícito. Acesso SSH funcional não é autorização irrestrita. Não acesse discos físicos para gravação sem gate D01, autorização própria, backup externo verificado e identificação do disco vazio dedicado. Não sonde discos físicos por conveniência.
- Preserve Core/Recovery publicadas, releases, snapshots consistentes e alterações de terceiros; publique revisões distintas. Não sobrescreva mídia publicada, rootfs ou cache para resolver falhas. Não desative testes, Polkit, assinaturas, proteções de disco ou recuperação para obter sucesso.
- Use `sudo -n` apenas para comandos autorizados; quando necessário o operador autentica com `sudo -v`. Não altere sudoers, não conceda NOPASSWD, não solicite ou imprima segredos, não procure chaves privadas antigas nem tente contornar autenticação. Nunca copie chaves privadas, senhas, identidade de máquina ou configuração privada do host para Git, logs, rootfs distribuído ou mídias.
- Preservar UI Qt Quick/Kirigami/C++23 não privilegiada, Engine Rust, interface D-Bus `org.prataos.Installer1`, executor Bash e ações Polkit distintas de simulação e gravação. Não modificar contratos, UX ou goldens aprovadas sem autorização.
- Preservar identidade persistente, diskseq, disco vazio, proteção da mídia, plano único vinculado ao remetente, expiração, confirmação, revalidação sob lock e assinatura confiável. Credenciais somente pelo canal privado previsto, nunca argv/logs/eventos. EOF, perda de serviço ou divergência de protocolo não são sucesso. Não repetir escrita automaticamente após falha.
- Flags genéricas `-O2 -pipe` no baseline; Zen 3, sched_ext, PGO/LTO e tuning apenas em perfis experimentais após testes comparáveis. O nome histórico do rootfs `zen3` não prova uso de `-march=znver3`. K3 é candidato futuro E06 após homologação física e baseline medido; compilar para inventário real e preservar K0/K2 como alternativas independentes. Não reduzir drivers ou subsistemas por presunção.

## 6. Estado de referência e proteção dos artefatos

Referência datada de 07/12/2026, não um segundo roadmap. Consultar `ROADMAP.md` para o estado mais recente. Fase A operacionalmente encerrada; não reiniciar A01–A06. 02.3–02.8 concluídas no escopo registrado; 02.4 formalmente encerrada por decisão do operador. Preservar VM E6. Próximo checkpoint funcional 02.9, depois 02.10 e Full; C02.1 parcial. K3 e os seis pilares não bloqueiam a primeira Full funcional. O operador solicitou consolidação documental e levantamento de identidade visual; não iniciar alterações visuais sem requisitos e aprovação.

| Artefato | Identidade / limite da evidência |
|---|---|
| Core/Recovery publicadas | `artifacts/iso/`; Core original de 04/12 com 833 registros e Kate; imutáveis; regressão 03.5/03.6 pendente. |
| Nova Core | `artifacts/iso/new.20261205/`; 828 registros, nove apps, sem Kate; integridade e auditoria estática aprovadas; C03 parcial (payload instalado via E6). |
| Full candidata | `artifacts/iso/new.20261205-full/`; 853 registros; build e integridade aprovados; C02.1 e integração v0.3/homologação pendentes. |
| Live gráfica QA | Mídia separada, baseada na Core original assinada para QA; QA v2 homologada em simulação; 02.4 formalmente encerrada por decisão do operador, limites preservados. |
| Core integrada QA E6 | Instalação offline, sete fases, boot K1 e login em VMware; preservar VM e ISO. Ver `docs/homologacao-core-02.8.md`. |

Lista canônica Core: Konsole, Dolphin, Ark, Spectacle, Gwenview, plasma-nm, plasma-pa, KScreen e KInfoCenter. Preservar Steam Flatpak, Firefox, ArtCraft e composição Full aprovada; IA local não é pacote padrão autorizado. Não confundir presença de Plasma no payload com desktop no ambiente Live; Full candidata CLI não equivale à Full definitiva gráfica.

A ISO QA está registrada na Builder em `/var/lib/gentoo-performance/qa-live/releases/gentoo-performance-qa-live-amd64.iso`, SHA-256 `f1f65dee7a1280024dbf3b28b7f0dce5e126f7aa4b48874a0ccb976c1ced610e`. O log de build está na cópia isolada `qa-source.ajDsHMJf/build-qa-live.log` sob `/var/lib/gentoo-performance/`. Verificar existência, hash e transferência antes de usar; não presumir que foi copiada ao host. Não reconstruir a ISO se o artefato válido estiver disponível. O El Torito UEFI registrado e o contrato D-Bus testado no WSL2 não demonstram boot ou Polkit gráfico real.

## 7. Infraestrutura de automação e QA

### Ambiente e acesso

- Checkout oficial: `/mnt/d/Code/Projetos/PrataOS` (`D:\Code\Projetos\PrataOS`); confirme com `git rev-parse --show-toplevel`.
- Host Windows, WSL2 Ubuntu para desenvolvimento, VMware Workstation para Builder e Testing independentes. OpenCode/Windows-MCP são opcionais; não dependências do build.
- Builder é ambiente oficial de build; Testing não gera releases. QA Live deve usar VM independente descartável; não reutilizar a Testing instalada como prova de boot Live. Verifique recursos do host antes de ligar VMs simultaneamente.

| Recurso | Builder | Testing |
|---|---|---|
| IP conhecido (DHCP) | `192.168.190.129` | `192.168.190.130` |
| SSH nativo WSL2 | Validado em 06/12 | Validado em 05/12 |
| Usuário / chave | `root` / `~/.ssh/prata-builder` | `prataqa` / `~/.ssh/prata-testing` |
| Kernel verificado | `6.18.65-gentoo-dist-bin` | `6.18.65-gentoo-prata-k1` |
| VMware Tools | Não verificado | 13.0.10 instalado |

Os IPs podem mudar. Verifique identidade do host e hostname antes de operar; não desative `StrictHostKeyChecking` ou aceite troca de host key automaticamente. As chaves ficam fora do repositório. Preserve a chave autorizada anterior da Builder; não altere autenticação, senhas ou configuração SSH sem necessidade e autorização.

Comandos de verificação de conectividade (executar apenas no escopo autorizado):

```bash
# Builder — conexão root, requer autorização de uso.
ssh -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=5 \
    -i ~/.ssh/prata-builder root@192.168.190.129 'whoami; hostname; uname -r'

# Testing — usuário sem root irrestrito.
ssh -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=5 \
    -i ~/.ssh/prata-testing prataqa@192.168.190.130 'whoami; hostname; uname -r'
```

SCP validado na Testing; transferência por SSH/tar validada na Builder durante 02.4-I. Utilize SSH/SCP nativos com a chave e host corretos; confira hashes após copiar artefatos. Não redescubra canais funcionais, procure senhas ou repita autenticações falhas sem hipótese nova. Na Builder, usar diretório isolado por tarefa; preservar releases originais. A recuperação de acesso root por `systemd.debug_shell=1` foi temporária; não a reative para automação. O acesso por chave foi verificado após a reinicialização normal.

### Privilégios administrativos na Testing

`prataqa` (UID 1001) possui sudo instalado, com autenticação do operador e apenas estes comandos administrativos documentados:

```bash
sudo -n /usr/bin/journalctl --no-pager -u polkit.service
sudo -n /usr/bin/systemctl --no-pager status polkit.service
```

O cache de autenticação pode não ser compartilhado entre sessões SSH. Se necessário, solicitar ao operador `sudo -v` no contexto apropriado; não repetir `sudo -n` após falha de autenticação. Foram verificadas a leitura do journal após autenticação e a recusa de `sudo -n /usr/bin/id`. Não habilite SSH root na Testing, não altere sudoers, não obtenha shell root nem use outros comandos privilegiados sem autorização específica. Para permissões adicionais, informar comando exato, finalidade e justificativa; não alterá-las autonomamente.

### VMware Tools e interação gráfica

Testing: `app-emulation/open-vm-tools` 13.0.10, USE `-X -resolutionkms -multimon`; `vmtoolsd.service` e `vgauthd.service` ativos e habilitados, verificados em 05/12. Não reinstalar nem mudar flags para solucionar problemas não demonstrados. Não presumir Tools disponíveis no Live QA ou Builder.

Windows-MCP está configurado globalmente e foi validado com OpenCode. QA05 comprovou SCP, foco da janela VMware via barra de tarefas, enumeração de janelas/elementos, mouse/cliques, abertura/fechamento do menu View e entrega estrutural de Escape/Tab. O suporte multimodal consumiu captura da janela VMware, mas a área do console estava preta; não houve confirmação visual do guest nem do recebimento das teclas nele. Não declarar automação gráfica do guest homologada com base nisso. Detalhes históricos em `docs/fase-13-qa-vmware-setup.md` e no ROADMAP.

Ordem de preferência: Bash local → SSH no guest autorizado → SCP para arquivos → `vmrun` autorizado para gerenciar VMs → Windows-MCP para interação visual → operador quando necessário. Não presumir Windows-MCP disponível para todos os agentes. Capture screenshots apenas após mudanças relevantes; reutilize a última captura válida. Se App switch falhar, use a barra de tarefas, já validada. Não repita Snapshot sem nova hipótese nem dispute mouse/teclado com o operador. Se não houver confirmação visual do guest, solicite intervenção quando necessária; não avance às cegas.

### QA do Installer e isolamento

- A confiança QA de 02.4 é distinta da confiança oficial de 02.3. Material assinado QA corresponde à Core original de 04/12, não à nova Core ou à Full. Nunca usar a chave QA para desbloquear 02.3 ou promover produção; verificar assinatura, fingerprint e referência contra fonte confiável. Não gerar chave/assinatura para contornar aprovação do responsável pela release.
- 02.4-J deve verificar o Live real: UEFI/K0, sessão local ativa Plasma/Wayland, SDDM, agente KDE Polkit, barramento de sistema e Engine, payload e mídia protegida. Verificar o usuário `plasmaqa` não administrativo e credencial temporária definida apenas pelo operador no ambiente descartável; não embutir senhas nem habilitar acesso remoto privilegiado por conveniência.
- 02.4-K/L/M: aprovação, recusa e cancelamento reais pelo operador no diálogo, com novos planos, identidade do destino revalidada e evidências independentes dos contadores de escrita antes/depois em dispositivo descartável. Não automatizar aprovação Polkit, simular a decisão humana, confundir cancelamento por matar o Engine com cancelamento do operador ou executar `--execute-plan-v1` nesses ensaios. Qualquer escrita inesperada ou identidade ambígua interrompe o teste.
- A instalação real só pode ocorrer nos checkpoints apropriados, com autorização expressa e VMDK vazio dedicado. Preservar isolamento, rede desligada nos testes offline e proteção da mídia de instalação. Não usar discos físicos, compartilhamentos que exponham dados do host, credenciais reais ou dispositivos não autorizados em QA. Não incorporar contas, credenciais, console privilegiado ou ferramentas exclusivas de QA às ISOs de produção.

## 8. Resposta final e handoff

Em português, de forma objetiva: **Status**, **Alterações**, **Testes** (comandos, resultados, ambiente e testes não executados), **Evidências** (caminhos, hashes ou logs), **Chamadas** (quando aplicável), **Pendências** e **Próximo checkpoint**. Para tarefas pequenas, use resposta proporcional ao escopo. Diferencie evidência observada de hipótese; nunca declare aprovação sem cumprir o aceite. Se houver bloqueio, preserve evidências e informe a menor intervenção necessária. Não inicie o próximo checkpoint ao terminar o atual.

### Registro de continuidade — 07/12/2026

02.8 concluída com instalação real offline, boot K1 e login. Não reabrir 02.4, 02.5-G, 02.6, 02.7 ou 02.8 por padrão. Próximo checkpoint funcional: 02.9. Manter limites de evidência da 02.4 e não tratar a chave QA como oficial. Não promover E6 a release, não usar a VM de referência para testes destrutivos; utilizar outro VMDK descartável autorizado. Não remover proteções para eliminar o diálogo administrativo: a política Live final deve ser especificada e testada, sem credenciais de QA. Ver `docs/homologacao-core-02.8.md` e `ROADMAP.md`.
