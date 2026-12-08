# MIGRATION.md — Consolidação do PrataOS

> **Transição GNOME + Calamares (G02, 08/12/2026):** nesta branch, `ROADMAP.md` prevalece sobre as decisões antigas de desktop, instalador, tema, contratos específicos do Engine e prioridade da RC1 KDE. O conteúdo histórico abaixo permanece como referência; as regras gerais de segurança, rastreabilidade e preservação dos artefatos continuam válidas. Não executar os builds antigos nem usar os contratos do instalador removido como requisitos de implementação do Calamares.


**Consolidação iniciada em 05/12/2026 | Atualização: 06/12/2026**

## 1. Decisão

PrataOS é o projeto oficial, no checkout existente `D:\Code\Projetos\PrataOS` (`/mnt/d/Code/Projetos/PrataOS`). O protótipo separado foi fonte de ideias e melhorias seletivas, não a base para um rebuild integral. A consolidação documental e o baseline A01–A06 estão operacionalmente encerrados, com pendências transferidas e registradas no ROADMAP. Os seis pilares já constam de AGENTS, ARCHITECTURE e ROADMAP. Não fazer merge de históricos nem reiniciar a consolidação.

O desenvolvimento principal segue com ChatGPT/Codex sob orientação do operador. Inkling/OpenCode via Basalt permanece opcional, exclusivamente para tarefas simples e explicitamente delegadas. As regras vigentes estão em `AGENTS.md`; este arquivo registra decisões de migração, não coordena o desenvolvimento corrente.

Não houve substituição integral do checkout, rootfs, VMs ou caches pelo protótipo. Houve adoção seletiva de melhorias e builds de novas revisões no projeto oficial, conforme as evidências A04–A06/C02/02.4-I. Esta atualização documental não executa migração ou build. Não apagar o novo repositório; mantê-lo como referência até avaliar seu valor. Não renomear pastas nem mudar remotes automaticamente.

## 2. O que preservar integralmente no baseline

| Área | Fonte / ativo histórico | Ação |
|---|---|---|
| Builder e Testing | VMware, checkout e snapshots existentes | Mantidos; verificar identidade, disponibilidade e recursos antes de usar, sem refazer A01 |
| Base e pacote | `config/`, `packages/`, `build/build-packages.sh`, manifests | Preservar; não recompilar por padrão; confirmar alterações locais |
| Portage | `manifests/gentoo-repository.lock` | Preservar snapshot e política de atualização; não trocar pelo Stage 3 mais novo automaticamente |
| Kernels | `config/kernel/`, `build/build-kernel.sh`, `build/install-kernel.sh`, `artifacts/kernels/` | Preservar K0/K1/K2 e manifests; K2 físico ainda pendente |
| NVIDIA | binpkgs, firmware, pacote K2, manifesto de fase 05 | Reutilizar somente conjunto compatível; não promover sem QA física |
| Mídias | `build/build-stage4.sh`, `build/build-media.sh`, `tests/media/`, `artifacts/iso/` | Preservar Core e Recovery publicadas, gerar revisões distintas |
| Armazenamento | `installer/storage-layout.sh`, `installer/storage-recovery.sh`, contrato em docs | Não alterar layout/CLI/locks sem revisão; preservar rollback e dados |
| Installer | `apps/prata-installer/`, `installer/engine/`, `installer/interfaces/`, `tests/engine/`, referências visuais | Manter Qt/C++/Rust/D-Bus/Polkit e roadmap v0.2→v1.0; não tocar sem coordenação |
| Evidências | `docs/`, `manifests/`, logs e testes | Manter histórico; não substituir por narrativa de projeto novo |

Caminhos e nomes são os referidos na documentação; confirmar existência no checkout real. Artefatos podem ser ignorados pelo Git e existir apenas na Builder/host. Não considerar ausência no Git equivalente à perda do artefato.

## 3. O que incorporar do novo projeto

| Item | Decisão | Critério de promoção |
|---|---|---|
| Seis pilares e planejamento | Adotar agora nos documentos | Já consolidados; implementação só nos checkpoints E/F |
| Bash nativo WSL2 e fluxo de agente | Adotar agora para edição/testes locais | Confirmar `pwd`, shell, código de saída e checkout correto; manter Builder Gentoo |
| Orquestrador/doctor do novo protótipo | Adotado seletivamente em A06 | Preflight somente leitura, `Makefile` fino e flock nos scripts de build; runner com lógica nova adiado. Preservar entrypoints. |
| Manifesto de build/lockfile | Preservar e reconciliar por artefato (A02/A04/A05) | Manifestos originais preservados/reconciliados; revisão nova com hashes próprios. Não reutilizar lockfile de outro rootfs nem confundir integridade com procedência completa. |
| Verificação Stage 3 e extração segura | Avaliar padrões | Comparar com scripts antigos; locks, staging, symlink, verificação criptográfica e recusa de sobrescrita testados |
| Chroot e namespace de montagem | Avaliar, não copiar automaticamente | Protótipo sem smoke privilegiado confirmado; revisar `sudo -n`, ordem args, mounts, locks e caminhos; testes reais em ambiente descartável antes de uso |
| Caches em filesystem Linux | Preservar os atuais; avaliar layout | Validar espaço, permissões, hashes, ABI/USE/CPU e isolamento; não copiar caches inteiros sem vantagem |
| Perfis generic/zen3-nvidia | Adaptar conceitos, não nomes de CLI | Manter `virtual`/`physical`; separar perfil de compilação de instalação. Testar CPU flags do executor e multilib |
| QEMU/OVMF e QA automatizada | Opcional, não bloqueia Full | Equivalência de boot, armazenamento, recuperação e desktop; não substituir VMware antes disso |
| PGO/LTO, sched_ext, políticas adaptativas | Adiar | Baseline físico e benchmarks antes de ativar; experimento reversível e documentado |

## 4. Conflitos conhecidos e decisões

- **Windows/WSL versus VMware:** o novo protótipo usa WSL2 para build; o antigo já possui Builder Gentoo e QA independente. WSL2 é ambiente de edição, testes locais e SSH nativo; não substitui a Builder. SSH da Builder (`root`, chave `~/.ssh/prata-builder`) e Testing (`prataqa`, chave `~/.ssh/prata-testing`) validados, com escopos de autorização distintos. Usar SSH/SCP, ferramentas Windows autorizadas via interoperabilidade WSL2 ou Windows-MCP quando necessário, e operador para intervenções humanas. Não expor chaves nem retornar aos wrappers PowerShell→WSL que causaram erros de exit code.
- **Raiz e diretórios:** o checkout oficial é `/mnt/d/Code/Projetos/PrataOS`; `D:\Code\Projetos\Prata` é referência histórica. O protótipo utilizava caminhos como `/mnt/d/Code/PrataOS` e `~/.prataos/`. Não colidir. Confirmar com `git rev-parse --show-toplevel`; nenhuma cópia/migração por presunção.
- **Flags:** antigo baseline genérico, com `make.zen3.conf` não aplicado; novo planeja `-march=znver3`. Preservar generic, manter K0 e live portáveis. O nome do rootfs histórico não prova otimização.
- **Mídias:** Core antiga inclui Plasma instalado, não é Core terminal-only. Recovery e Core aprovadas historicamente devem permanecer imutáveis durante v0.3; correção de apps entra em revisão separada.
- **Lista Core:** A03 decidiu nove apps, sem Kate. A04/A05 construíram e verificaram estaticamente a Core de 828 registros, em revisão separada da original de 833 registros com Kate. C03 homologará a revisão nova, inclusive BL-001 no primeiro login. 03.5 preserva a regressão da Core original; 03.6, da Recovery original.
- **Pacotes:** preservar decisões Steam Flatpak, Firefox binário, ArtCraft Launcher e IA local não incluída. Objetivos de IA e gaming avançado não autorizam alteração da lista Full sem aprovação.
- **Portage e confiança:** o documento inicial diz snapshot não fixado; fase 03 e fase 04 registram o commit fixado depois. Confirmar lock real, não retroagir estado inicial. Assinatura de Stage 3 e confiança do Installer são contratos distintos; não trocar chaves de release por chaves QA.
- **Instalador:** não duplicar planejamento nem substituir Engine. v0.2 já possui caminho interno do executor e simulação; falta validar o fluxo real pela interface segundo o backlog. 02.1/02.2 concluídas conforme documentação. 02.4 usa confiança QA exclusiva da Core original; 02.4-N.1–N.5 validadas; N.6 preparada para aplicação e revisão pelo operador; N.7 (encerramento formal) pendente. 02.5 é o próximo checkpoint funcional após N.7, com launcher de teste e sem escrita real; 02.3 permanece bloqueada. Não tratar build como homologação, nem material QA como oficial. Não sobrescrever arquivos ativos de outro trabalho.
- **Segurança física:** a dispensa histórica de benchmarks/backup não autoriza particionar disco físico. Exigir backup verificado, plano, disco vazio dedicado e aprovação. Secure Boot pendente.

## 5. Plano operacional incremental — registro de consolidação

Os IDs M01–M06 abaixo são históricos da migração seletiva; não formam uma fila paralela ao ROADMAP. Não reiniciá-los automaticamente.

| Passo | Operação | Aceite/limite | Estado registrado em 06/12 |
|---|---|---|---|
| M01 (A01) | Adotar documentação na raiz e inventariar checkout antigo | Git correto, arquivos/artefatos e frentes ativas identificados; sem build nem privilégios | Operacional; A01 validado. |
| M02 (A02) | Inventariar baseline e procedência | Hashes, manifests e releases conhecidos; faltantes listados; preservar outputs publicados | Operacional; A02 validado, lacunas registradas. |
| M03 (A06) | Comparação seletiva dos scripts dos dois projetos, se novo checkout disponível | Relatório de diferenças por componente, com ganho, risco e custo; não exige acesso ao novo projeto para retomar o antigo | Operacional em A06; adoções, adiamentos e descartes registrados. |
| M04 | Propor patches isolados para gaps confirmados | Um checkpoint por melhoria; testes de sucesso/falha e revisão; aprovação antes de operações privilegiadas | Operacional no escopo A06; preflight, Makefile e flock. |
| M05 | Promover melhorias úteis | QA no ambiente descartável, ausência de regressão, rollback simples, manifests; sem bloquear Full por melhorias opcionais | Parcial; testes estáticos e locks em C02; regressão integral de build-packages.sh pendente. |
| M06 | Encerrar consolidação | Roadmap atualizado, componentes rejeitados/adiados registrados; novo protótipo mantido como referência até decisão do usuário | Encerrado operacionalmente no escopo Milestone A; pendências transferidas ao ROADMAP, sem aceite funcional presumido. |

### Decisões registradas após A06

- Adotados: `build/preflight.sh` (somente leitura, `--full` para hashes), `Makefile` como orquestrador fino e flock em `build/build-packages.sh` e `build/build-media.sh`. Testes estáticos, guards e preflight passaram no escopo documentado; C02 verificou locks, não a regressão integral de build-packages.sh.
- Adiados: runner com lógica nova, QEMU/OVMF, PGO/LTO, sched_ext e perfil Zen 3 na Builder. E06 planeja K3 personalizado após homologação física D01–D04 e baseline E01; não substituir K0/K1/K2.
- Descartados: substituir a Builder pelo protótipo/WSL2, reconstruir mídias ou binpkgs por estética, reescrever manifestos sem procedência. Não reabrir decisões sem benefício demonstrado e autorização.
- Artefatos separados: Core/Recovery originais em `artifacts/iso/`; nova Core de 828 registros em `artifacts/iso/new.20261205/`; Full candidata de 853 registros em `artifacts/iso/new.20261205-full/`. C03, C02.1 e v0.3 têm critérios ainda pendentes. ISO Live QA independente construída em 02.4-I, SHA-256 `f1f65dee7a1280024dbf3b28b7f0dce5e126f7aa4b48874a0ccb976c1ced610e`; preservada como primeira revisão; QA v2 posteriormente homologada, SHA-256 `6a2a5254a7e01d5ca0156abd5c2bb770c7e1b4c8219a17d01e255ad7209d2ae3`. Não promover artefatos nem substituir os publicados por esta consolidação.

### 5.1 Política de reaproveitamento de artefatos

Antes de reutilizar, registrar origem, tamanho/hash, assinatura conforme política aplicável, arquitetura/ABI, versão, USE, CPU flags, dependências, snapshot Gentoo e compatibilidade kernel/driver. Validar artefatos e origem confiável, não somente o arquivo de hash que os acompanha. Se incompatível ou sem procedência suficiente, reconstruir apenas o conjunto necessário, com nova identificação. Não misturar binários Zen 3 com live/recovery genérico indiscriminadamente. Nunca copiar credenciais, máquina-id, UUID de destino, configuração de rede privada, chaves SSH ou chave privada de assinatura para release.

### 5.2 Retorno seguro

Preservar releases, snapshots desligados/consistentes e checkout existente. Fazer alterações focadas e manter diffs auditáveis. Não usar `git reset --hard`, `git clean`, formatação, remoção de caches/rootfs ou substituição de ISO publicada como mecanismo de migração. Se houver falha, parar e preservar evidências; restaurar apenas arquivos próprios mediante autorização e usar o contrato de recuperação existente. Não confundir Git com backup de discos/VMs.

## 6. Retomada do desenvolvimento (fluxo vigente)

1. Confirmar o checkout oficial, branch, working tree e tarefas ativas. Preservar alterações existentes. Ler `AGENTS.md` e o checkpoint pertinente do `ROADMAP.md`.
2. Desenvolvimento principal: ChatGPT/Codex sob orientação do operador. O operador executa comandos quando o assistente não tem acesso direto ao ambiente, autoriza privilégios, intervenções nas VMs e promoção de artefatos.
3. Inkling/OpenCode somente quando o operador delegar uma tarefa simples e delimitada; sem integração autônoma, builds, privilégios, assinaturas, gerenciamento de VMs ou discos. Revisar resultados antes de incorporá-los.
4. Estado em 06/12: Fase B prioritária; N.1–N.5 validadas; próximo N.6 e N.7, depois 02.5. 02.3 aguarda material oficial; C02.1 é frente secundária parcial. Não iniciar tarefas concorrentes sem autorização. A ordem e o aceite vigentes estão no ROADMAP.
5. O contexto temporário de transferência do OpenCode foi descontinuado; não é necessário carregá-lo, recriá-lo ou reiniciar A01. Os contratos e evidências permanecem em `docs/`, `manifests/` e `artifacts/`.

## 7. Limites da consolidação

A proposta original de 05/12 utilizou a documentação histórica (`docs.zip`, 15 documentos) e o AGENTS.md do protótipo, sem inspeção direta do ambiente naquele momento. A atualização de 06/12 usa as evidências A01–A06/C01/C02, a documentação revisada, os resultados relatados de SSH, o teste D-Bus e o log bem-sucedido de 02.4-I. Não reexecuta esses testes nem verifica diretamente o checkout, as VMs ou os artefatos atuais. O histórico permanece no ROADMAP; as pendências não são aprovações.

A consolidação está encerrada operacionalmente, sem substituir a Builder ou migrar integralmente o protótipo. Não há autorização para excluir o protótipo, alterar Git/remotes, promover release ou executar operações privilegiadas. A regressão integral de build-packages.sh permanece aberta; os gates da Full, da nova Core, do Installer e do hardware físico continuam no ROADMAP e nos contratos normativos. Qualquer nova migração ou alteração arquitetural exige decisão explícita do operador.

## Atualização de consolidação — 02.4-N.6

ISO QA v2 construída, transferida e homologada nos três cenários reais, sem substituição manual de binários; contadores de escrita e descarte zerados nos dois discos no ensaio completo. Core/Full futuras ainda não reconstruídas com a correção. 02.4-N.1–N.5 validadas; N.6 preparada para aplicação e revisão pelo operador; N.7 (encerramento formal) pendente. 02.5 é o próximo checkpoint funcional após N.7, com launcher de teste e sem escrita real; 02.3 permanece bloqueada. Ver `docs/qa-polkit-02.4.md` para evidências, hashes e limites. Nenhuma migração adicional, promoção de mídia ou substituição do rootfs oficial foi realizada.
