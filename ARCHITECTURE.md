# ARCHITECTURE.md — PrataOS

> A arquitetura atual da workstation está em [README.md](README.md) e [ROADMAP.md](ROADMAP.md). Este documento preserva o desenho histórico da linha Plasma/Builder.

> **Transição GNOME + Calamares (G02, 08/12/2026):** nesta branch, `ROADMAP.md` prevalece sobre as decisões antigas de desktop, instalador, tema, contratos específicos do Engine e prioridade da RC1 KDE. O conteúdo histórico abaixo permanece como referência; as regras gerais de segurança, rastreabilidade e preservação dos artefatos continuam válidas. Não executar os builds antigos nem usar os contratos do instalador removido como requisitos de implementação do Calamares.


**Arquitetura consolidada · 05/12/2026 | Atualização: 06/12/2026**

Este documento define a direção técnica e os contratos do PrataOS. A01–A06 foram encerrados operacionalmente em 05/12/2026, com limitações e pendências explicitamente registradas no `ROADMAP.md`. O estado corrente e os critérios de aceite pertencem ao ROADMAP e aos documentos normativos de `docs/`; `AGENTS.md` define a operação dos agentes. Confira código, Git, artefatos e logs pertinentes antes de executar uma tarefa, sem reiniciar o inventário histórico. Propostas futuras não são declarações de implementação.

## 1. Decisões fundamentais

- Gentoo AMD64 com glibc, multilib, Portage e systemd. KDE Plasma/KWin sobre Wayland, com XWayland para compatibilidade. Não retomar COSMIC.
- Reutilizar tecnologias maduras; reproduzir a filosofia de integração de hardware, software, gerenciamento de recursos e recuperação do macOS, não substituir o Linux nem clonar sua interface. O Installer mantém a experiência visual já aprovada, inspirada no macOS.
- Entregar uma estação de trabalho funcional antes de serviços próprios. Prioridades de uso: jogos, IA local, navegação e renderização de vídeo. Prioridade de uso não implica aprovação para empacotar aplicações novas.
- Desempenho, latência, compatibilidade, segurança e recuperação são requisitos simultâneos. Aceitar consumo adicional de disco ou RAM apenas se medição demonstrar benefício real e não comprometer cargas concorrentes.
- Kernel upstream e componentes Gentoo com versões controladas; nenhuma atualização indiscriminada de snapshot ou troca de stack.

## 2. Hardware e perfis

Alvo: Ryzen 7 5700X (Zen 3), RTX 5060 Ti 16 GB, 32 GB RAM DDR4, MSI B550M PRO-VDH, SSD NVMe Fanxiang S660 2 TB, monitor 1920 × 1080 a 144 Hz. Conferir inventário físico e variante da placa-mãe, controladores, firmware, CPU flags e discos antes de alterar Kconfig ou selecionar dispositivos. O documento de kernels menciona a variante WiFi; o inventário real prevalece.

| Dimensão | Baseline | Evolução |
|---|---|---|
| Perfil Portage | `default/linux/amd64/23.0/systemd`, multilib, conforme documentação | Manter até decisão explícita; não confundir perfil Gentoo com perfil PrataOS |
| Perfil de instalação | `virtual` / `physical` | Preservar interface atual do Installer; não renomear argumentos |
| Perfil de compilação | genérico `-O2 -pipe` | `zen3` experimental, `-march=znver3 -O2 -pipe` somente após validação |
| Perfil de kernel | K0 Recovery, K1 Virtual, K2 físico | K2 candidato otimizado separado (E03); K3 personalizado futuro (E06), após D01–D04 e E01 |

O nome histórico do rootfs `/var/lib/gentoo-performance/rootfs/zen3` não comprova compilação Zen 3. A Builder VMware omitiu instruções que o GCC pode emitir com `-march=znver3`; não aplicar essa flag globalmente até provar compatibilidade do ambiente que executa binários durante o build. `CPU_FLAGS_X86` deve ser apurada no ambiente de execução, não inferida do nome do processador. Binários de recuperação e live genéricos permanecem independentes.

## 3. Topologia de desenvolvimento e cadeia de build

```mermaid
flowchart TD
    O[Operador: decisões, autorização e QA] --> C[ChatGPT / Codex: desenvolvimento principal]
    O --> L[OpenCode / Inkling: tarefas simples delegadas]
    C --> S[Windows / WSL2 Ubuntu: Bash e testes locais]
    L --> S
    S --> R[Checkout PrataOS e configuração versionada]
    R --> B[Builder Gentoo VMware: build e Portage]
    B --> P[Rootfs separado, binpkgs e kernels]
    P --> A[Stage 4 auditado e manifests]
    A --> I[Core / Full / Recovery UEFI]
    I --> T[Testing / VM descartável independente]
    T --> H[Hardware físico: autorização e QA]
    R --> E[Installer e Engine: testes locais]
    E --> I
    A --> Q[ISO Live gráfica QA isolada]
    E --> Q
    Q --> V[VM descartável: Polkit real, sem escrita]
```

O desenvolvimento principal é conduzido com ChatGPT e/ou Codex, sob orientação do operador. Quando o assistente não possui acesso ao ambiente, o operador executa comandos e devolve evidências. OpenCode/Inkling via Basalt é opcional e restrito a tarefas simples explicitamente delegadas, conforme `AGENTS.md`; não assume a integração, operações privilegiadas ou a coordenação do roadmap.

O WSL2 é ambiente de desenvolvimento e testes de ferramentas; a Builder Gentoo existente continua ambiente de produção das imagens. Não migrar VMs ou rootfs só para padronizar o fluxo. A Testing VM recebe artefatos, não é fonte para gerar imagens de produção. QEMU/OVMF é alternativa futura para QA automatizada; VMware K1 continua baseline até equivalência comprovada. A homologação Live requer VM descartável apropriada, distinta da sessão instalada na Testing.

Checkout oficial: `D:\Code\Projetos\PrataOS` (`/mnt/d/Code/Projetos/PrataOS`). Confirmar a raiz com Git. O antigo caminho `D:\Code\Projetos\Prata` é histórico. O rootfs da Builder permanece em `/var/lib/gentoo-performance/rootfs/zen3`; o nome não comprova otimização Zen 3. O protótipo separado não deve sobrescrever esses dados. Não executar Builder e Testing simultaneamente quando a soma dos recursos exceder o host; as alocações históricas foram 22 GiB e 12 GiB em um host de 32 GB.

Acesso SSH nativo WSL2 validado na Builder (`root`, 192.168.190.129, chave `~/.ssh/prata-builder`) e Testing (`prataqa`, 192.168.190.130, chave `~/.ssh/prata-testing`). IPs sujeitos a DHCP; validar host key e identidade, respeitar autorização e não expor chaves. SCP validado na Testing e transferência SSH/tar na Builder. VMware Tools instalado na Testing; privilégios administrativos restritos e Windows-MCP opcional, com limitações de validação gráfica. Os comandos e limites operacionais estão em `AGENTS.md` e `docs/fase-13-qa-vmware-setup.md`; a disponibilidade do canal não autoriza uso privilegiado.

A06 adotou preflight somente leitura, Makefile fino e locks nos scripts de build. C02 verificou locks no escopo registrado; a regressão completa de `build/build-packages.sh` permanece pendente. Preservar os entrypoints e registrar os limites de cada teste.

### 3.1 Contratos do build

- Stage 3 oficial autenticado com chave confiável, verificação de assinatura e conteúdo; snapshot Portage autenticado e fixado (baseline documentado `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`, verificar `manifests/gentoo-repository.lock`).
- Preservar toolchain existente: GCC/binutils/glibc, LLVM/Clang, Rust; USE, keywords, package sets e versões versionadas. Dependências 32/64 bits necessárias para Steam e drivers.
- Binpkgs são reutilizados somente com origem, assinatura conforme política do repositório, hashes, versão, ABI, USE, CPU e dependências compatíveis. Não regenerar assinaturas artificialmente nem aceitar pacotes incompatíveis para evitar compilação.
- Configuração versionada separada de caches, rootfs, estado, logs, locks e segredos. Uma área Linux (ext4 ou filesystem Linux compatível validado) para build; nunca rootfs no NTFS/DrvFS. Backups/snapshots e armazenamento persistente mantidos.
- Locks por perfil abrangem operações que alteram o mesmo rootfs; verificar caminhos absolutos/canônicos, symlinks, mounts existentes e filesystem antes e dentro da fronteira privilegiada. Extrair em staging, validar antes de publicar, não sobrescrever rootfs existente.
- Chroot apenas autorizado: namespace de montagem privado, propagação privada, `/run` do host não compartilhado, `/dev` mínimo conforme necessidade, `/proc` e demais mounts com opções adequadas à operação, cleanup dos recursos próprios. Namespace não é sandbox; código/payload precisa ser confiável. Smoke somente leitura deve efetivamente montar rootfs read-only e não anunciar isso com apenas `/proc` ro. Preservar códigos de saída; validar com testes reais.
- `sudo -n` em automação autorizada; operador autentica previamente com `sudo -v` quando necessário. Não conceder NOPASSWD amplo nem alterar sudoers.
- Registrar commit do projeto (incluindo dirty tree se houver), snapshot Gentoo, perfil, configurações, versões, manifests, hashes, build/test logs e ambiente de execução. Não confundir reconstrução rastreável com reprodução byte a byte; afirmar esta última somente após comparação real.

## 4. Sistema base e desktop

| Camada | Stack vigente ou decisão de referência |
|---|---|
| Kernel/boot | Gentoo Linux 6.18.65 documentado; Dracut, systemd-boot e BLS no sistema instalado |
| Rede/serviços | systemd, NetworkManager, systemd-resolved, Polkit, nftables, journald; networkd mascarado no alvo para não concorrer com NM |
| Gráficos | Mesa/DRM, Vulkan loader, NVIDIA no perfil físico, Wayland e XWayland |
| Desktop | Plasma 6.7.6, KWin, Qt 6, KDE Frameworks, SDDM; versões do snapshot, não promessa de latest |
| Áudio/vídeo | ALSA, PipeWire, WirePlumber, FFmpeg |
| Jogos | Steam via Flatpak/Flathub, i386 compat, Proton gerenciado pelo Steam; manter correções X/uinput e acesso restrito à sessão local |
| Aplicações | firefox-bin e ArtCraft Launcher; IA local não aprovada como pacote padrão; outros apps sob decisão do operador |

Core já possui desktop instalado: não tratá-la como ISO apenas de terminal. Diferenciar o ambiente live K0 de console da sessão Plasma do sistema instalado. A03 decidiu a lista canônica de nove apps: Konsole, Dolphin, Ark, Spectacle, Gwenview, plasma-nm, plasma-pa, KScreen e KInfoCenter, sem Kate. A04/A05 produziram e verificaram estaticamente a nova Core de 828 registros; a Core original de 833 registros, com Kate, permanece imutável. C03 homologará a nova revisão, sem substituir 03.5.

A Full candidata C02 possui 853 registros (828 + 25), incluindo Gamescope, GameMode, MangoHud, SDL2 e mpv, além da base aprovada. Preservar Steam Flatpak/Proton, sem duplicar DXVK/VKD3D-Proton. Blender, Lutris, OBS Studio e IA local não são incluídos por padrão. C02.1 ainda requer validação e decisão de escopo; presença de binários não comprova integração funcional. A Full definitiva amplia o payload aprovado e introduz live gráfico com Installer v0.3; a candidata CLI não satisfaz esse contrato. Não duplicar serviços nem empacotar ferramentas por conveniência. Fonte de composição: `docs/fase-13-full-manifest.md`.

**Decisão de 07/12/2026 (v1.0):** a composição futura da Full exclui Gamescope, inclusive extensões distribuídas e sessões/wrappers. KWin Wayland permanece o compositor; Steam/Proton, GameMode, MangoHud e SDL2 são preservados. O registro C02 acima é histórico. A remoção e a ausência no próximo artefato devem ser verificadas pelo pipeline; não alterar a Core homologada.

### 4.1 Kernels e GPU

- K0 `6.18.65-gentoo-dist-bin`: recovery independente, armazenamento e ferramentas Btrfs. Manter fallback confiável.
- K1 `6.18.65-gentoo-prata-k1`: VMware, drivers virtuais e Mesa; validado em VM. Não usar esse ambiente para alegar desempenho da RTX.
- K2 `6.18.65-gentoo-prata-k2`: hardware físico; AMD P-State, NVMe, microcódigo, USB, rede, áudio. Kconfig genérico e sched_ext desabilitado no baseline.
- NVIDIA Open `595.112.07` documentado: módulos, GSP e bibliotecas de usuário ELF32/64 devem corresponder ao K2. Kernel, initramfs, módulos, firmware e user space são um conjunto de atualização; validar vermagic e dependências antes de publicar. CUDA para workloads de IA é opção futura, não dependência obrigatória da Full.
- Atualização de kernel/driver deve preservar K0, possibilidade de boot anterior e coerência da ESP. Secure Boot precisa de decisão e teste explícitos antes de homologação física.

### 4.2 K3 personalizado (planejamento futuro)

E06 prevê um kernel específico para o hardware físico, após D01–D04 e E01. Partir da configuração K2 validada, inventariar CPU e dispositivos reais (PCI/USB, armazenamento, rede, áudio, firmware, periféricos e hotplug), registrar requisitos de workloads e dependências Kconfig. Reduzir seletivamente drivers, arquiteturas e subsistemas que comprovadamente não são necessários. A ausência de módulo em `lsmod` não comprova que seu suporte é dispensável.

Compilar localmente em ambiente físico compatível, com flavor, árvore de módulos, initramfs e entrada de boot separados. Usar opções suportadas pelo Kbuild; não transpor automaticamente flags de espaço de usuário. Manter NVIDIA e firmware correspondentes, systemd/cgroups, segurança, Steam/Proton, Flatpak, IA e containers conforme cargas aprovadas. Preservar K0/K2 como fallback independente e K1 para VMware; manter K2 como padrão até promoção explicitamente autorizada.

Aceite: procedência e diff K2→K3, boot/reboot, recuperação e rollback, desktop/GPU, armazenamento, rede, USB/áudio e demais periféricos, workloads aprovados e benchmarks A/B repetíveis contra K2, estabilidade e ausência de regressões inaceitáveis. Definir limites numéricos antes dos ensaios; não prometer ganhos por reduzir drivers. Fonte detalhada: `docs/fase-04-kernels.md`. Nenhuma configuração K3 está homologada ou autorizada para instalação por este documento.

## 5. Artefatos e instalação

Cadeia existente: `build/build-stage4.sh` prepara rootfs higienizado; `build/build-media.sh` monta mídia; Catalyst 4.2.0 (ferramenta documentada, exceção restrita à Builder), Dracut, SquashFS e xorriso/libisoburn geram mídia UEFI. Preservar scripts e manifestos reais. Core e Recovery publicados são artefatos imutáveis durante a integração Full. Novas revisões recebem nomes/manifests/hashes distintos.

- Stage 4 remove homes, hashes de senha, machine-id, chaves SSH, chaveiros/caches locais e configuração de rede/UUID da Builder. Auditoria antes de empacotar e publicar.
- Core: `gentoo-prata-core-stage4.tar.zst`, `gentoo-performance-core-amd64.iso` (K0 live, CLI offline, payload, kernels). Recovery: `gentoo-performance-recovery-amd64.iso` (K0 live independente).
- Full: payload versionado e referência assinada, live Plasma/KWin/Wayland e Installer/Engine; identidade da edição e espaço mínimo explícitos. Uma Full candidata CLI não equivale à Full aprovada com Installer.
- Hashes verificam integridade; assinatura da referência com chave pública confiável independente do payload autentica procedência. Chaves de QA não são chaves de release; privadas não entram em mídia, logs ou Git. Rotação/revogação e fingerprint sob responsabilidade do operador.

### Estado e separação das mídias (referência de 06/12/2026)

| Artefato | Identidade e escopo de validação |
|---|---|
| Core/Recovery originais | `artifacts/iso/`; Core de 833 registros, com Kate; preservadas imutáveis. Regressões 03.5/03.6 pendentes. |
| Nova Core | `artifacts/iso/new.20261205/`; 828 registros, sem Kate. Integridade e verificações estáticas aprovadas; homologação C03 parcial: payload instalado e boot K1 via E6; demais ensaios pendentes. |
| Full candidata | `artifacts/iso/new.20261205-full/`; 853 registros. Build/integridade aprovados; C02.1 e v0.3 pendentes. |
| Live gráfica QA | Mídia independente de 02.4, construída da Core original, K0, material de confiança exclusivo de QA; QA v2 homologada nos três cenários, encerramento formal da 02.4 (ressalvas documentais preservadas); sem promoção de produção. |

A ISO QA foi gerada em 06/12 (`gentoo-performance-qa-live-amd64.iso`, SHA-256 `f1f65dee7a1280024dbf3b28b7f0dce5e126f7aa4b48874a0ccb976c1ced610e`) usando `build/build-qa-live.sh` e `config/qa-live/`. O log comprova hashes dos insumos/payload, assinatura QA, geração de SquashFS e El Torito UEFI; não comprova boot, sessão gráfica ou autenticação real. Verificar publicação e cópia antes de uso. A mídia usa a Core original assinada para QA, não a nova Core ou a Full. Nenhuma conta, credencial, chave de confiança exclusiva de QA ou console administrativo de QA deve entrar na produção. Não confundir a assinatura QA com a confiança oficial posteriormente validada em 02.3 (ver relatório 02.8).

**Core integrada E6 (07/12):** mídia de homologação separada, com payload oficial da candidata de 05/12, K0 Live e instalação K1. Não substitui Core/Recovery publicadas ou Full. Ver `docs/homologacao-core-02.8.md`.

### 5.1 Installer e Engine (contrato preservado)

```mermaid
flowchart LR
    U[Qt Quick / Kirigami / C++23] -->|D-Bus org.prataos.Installer1| E[Prata Engine Rust]
    E --> P[Polkit: ações distintas de simulação e gravação]
    E --> V[Inventário, plano único e preflight autenticado]
    V --> X[Executor Bash existente]
    X --> D[Disco dedicado vazio]
    X -->|eventos v1 + exit code| E
    E -->|fases e resultado| U
```

UI não roda como root nem executa shell arbitrário. Engine controla autorização, planos e execução. Preservar XML D-Bus, `GetInventory`, `Prepare`, `StartTest`, ação Polkit específica de gravação, contrato `--preflight` e `--execute-plan-v1`, sem ampliar operações arbitrárias. O caminho real de gravação via Engine/UI foi demonstrado em 02.8; recusas e interrupção ainda devem cumprir v0.2.

Inventário rejeita destino sem identidade persistente, mídia live não atribuível, fora de UEFI, disco ocupado/assinaturas ou espaço insuficiente. Conferir modelo, WWN/serial, bytes e `diskseq`; proteger mídia e dependências; plano vinculado ao remetente, prazo de reivindicação inicial, uso único e confirmação interna exata; revisão gráfica sem prazo e plano criado no clique de confirmação; plano reivindicado não expira pelo TTL durante Polkit; revalidar após autorização e sob lock compartilhado antes de gravar. Senhas transitam pelo canal privado previsto, nunca argv/logs/eventos. Diagnósticos em stderr; protocolo de stdout `PRATA_EXECUTOR_V1` com fases ordenadas `validate`, `verify_media`, `storage`, `deploy`, `configure`, `boot`, `finalize`. `done` mais exit 0 é sucesso; EOF, divergência e perda de serviço são indeterminados, nunca sucesso automático. Não repetir operações de escrita após falha sem revalidação e ação humana.

Preservar PoC v0.1, 56 golden screenshots e acessibilidade. v0.2 entrega instalação em disco vazio; v0.3 Full; v1.0 Prata Setup antes do primeiro login SDDM, conta local idempotente, sem credenciais temporárias de QA. Fonte detalhada: `docs/prata-installer-v0.1.md` e `docs/prata-installer-v0.2.md`.

**Estado de integração (07/12/2026):** 02.8 concluída no VMware com ISO E6, sete fases, boot K1 e login. 02.9/02.10 pendentes; gate Full preservado. Ver `docs/homologacao-core-02.8.md`.

**Contrato E6:** `PrepareInstall(stssss)` recebe ID, capacidade, hostname, login, nome completo e teclado; `StartInstall(ssbh)` usa confirmação interna e credenciais em memfd selado, com pipe privado ao executor. O usuário confirma a destruição visualmente. `--system` não habilita gravação real; `--system-install` foi ativado temporariamente na VM autorizada. Nome completo separado do login; layout Live via Plasma, persistência a verificar no sistema instalado. Não relaxar Polkit globalmente; uma política Live sem senha adicional ainda é proposta e deve limitar a autoridade da sessão e resistir a clientes indevidos, inclusive processos sob o mesmo UID.

### 5.2 Armazenamento e recuperação

Contrato normativo: `docs/contrato-armazenamento-recuperacao.md`. GPT, ESP dedicada FAT32 de 2 GiB em `/boot`, Btrfs no restante. Subvolumes irmãos: `@root`, `@home`, `@games`, `@ai`, `@render`, `@cache`, `@snapshots`, `@swap`. Dados em `/home` e `/srv/{games,ai,render}`; `@cache` fora do rollback; `@swap` reserva sem swapfile ativo por padrão.

`plan` somente leitura; `apply` verifica disco vazio, identidade e confirmação. Recuperação offline por PARTUUID, snapshot somente leitura de @root e cópia autenticada por hashes da ESP do mesmo ponto; validar coerência kernel/módulos/BLS/initramfs, restaurar preservando dados e `@root-abandoned-*`, publicar loader.conf por último. A gravação Btrfs e FAT32 não é atômica em conjunto; recuperação interrompida precisa poder ser retomada. Snapshot local não substitui backup externo. Dual boot, LUKS2 e SSD substituto não integram o fluxo inicial.

## 6. Arquitetura evolutiva: seis pilares

A arquitetura proposta usa observação, decisão de política e atuação através de interfaces Linux existentes. Não criar um daemon central privilegiado antes de provar necessidade. Se necessário, serviços pequenos em Rust, configuração versionada, IPC D-Bus e privilégios mínimos; sem transferir responsabilidades de Portage, systemd, KWin, PipeWire ou kernel sem evidência.

| Pilar | Mecanismos candidatos (não implementados por este documento) | Métricas / salvaguardas |
|---|---|---|
| Semantic Scheduling | Classes de carga (interativa, jogo, IA, render, fundo), scopes/slices systemd, cgroups v2, EEVDF; sched_ext experimental depois | p95/p99 latência, frame times, throughput, justiça; fallback upstream, não fixar RT indiscriminadamente |
| Adaptive Resource Management | PSI CPU/memória/I/O, MGLRU quando disponível, zram/zswap comparados, limites e pesos de cgroup, sensores de GPU suportados | pressão, OOM, thrashing, VRAM, throughput; histerese, limites conservadores, não matar processos automaticamente |
| Low-Copy Architecture | DMA-BUF, buffers compartilhados PipeWire/Wayland, Vulkan/external memory quando suportado, sincronização explícita | bytes copiados, CPU, tempo de frame; validar suporte NVIDIA e fallback, não presumir zero-copy |
| Latency-First Desktop | KWin, frame pacing, input, PipeWire quantum e prioridades dentro de limites testados; tuning sob cargas concorrentes | input-to-display quando mensurável, p95/p99 frame times, xruns; preservar áudio estável e compatibilidade |
| Profile-Guided System Optimization | PGO/LTO por pacote, flags seletivas, perfis de carga e telemetria local; automatizar candidatos | ganho repetível, tempo de build, tamanho, estabilidade, versões e profiles rastreáveis; reversível |
| Reliability by Design | locks, artefatos autenticados, matriz QA, checkpoints Btrfs/ESP, K0, logs, health checks e rollback | taxa de sucesso, falhas injetadas, recuperação, ausência de perda de dados; sem falso sucesso |

As decisões de política devem ser explicáveis, com limites, opt-out/fallback e logs sem segredos. Telemetria permanece local por padrão. Não inventar otimizações equivalentes a Apple Silicon: hardware, drivers e modelo de memória são diferentes.

## 7. Protocolo de desempenho e release

Registrar hardware/firmware, kernel, driver, temperatura, energia, resolução/refresh, configurações de aplicação, cache e cargas de fundo. Comparar A/B no mesmo hardware; usar aquecimento consistente, múltiplas rodadas, mediana e percentis, dados brutos e variabilidade. Selecionar jogos, modelos/quantização, navegadores e projetos de render com o operador. Exemplos: FPS e 1% lows/frame times, tokens/s e tempo até primeiro token, latência de desktop, tempo de render, CPU/RAM/VRAM e energia. Definir limiar de ganho/regressão antes do experimento, não após os resultados.

Promoção: testes estáticos/fixtures → Testing VM independente → hardware físico autorizado → comparação e estabilidade → release versionada, recuperação e fallback. Performance em VMware/WSL2 não substitui a do alvo. Não declarar superioridade sobre Windows ou macOS sem benchmark comparável. Os testes de baseline/estabilidade e backup dispensados em fase histórica não constituem aprovação para futuras gravações físicas.

## 8. Rastreabilidade

Documentos primários da implementação: `docs/fase-02-sistema-raiz.md`, `docs/fase-03.md`, `docs/fase-04-kernels.md`, `docs/fase-05-nvidia-k2.md`, `docs/fase-06-plasma-steam-testing.md`, `docs/fase-13-stage4-iso-core.md`, `docs/fase-13-qa-vmware-setup.md`, `docs/contrato-armazenamento-recuperacao.md`, `docs/prata-installer-v0.1.md`, `docs/prata-installer-v0.2.md`. O antigo contexto de transferência do OpenCode foi descontinuado e não é fonte necessária. `docs/fase-13-full-manifest.md` registra composição e políticas da Full. Os seis pilares foram incorporados do planejamento do protótipo; as regras vigentes de trabalho estão em `AGENTS.md`, o progresso em `ROADMAP.md` e as decisões de reaproveitamento em `MIGRATION.md`.

### Correção de cancelamento Polkit (02.4)

Polkit-Qt 0.201.1 exporta `AsyncResult::setCancelled()` e o agente KDE 6.7.6 invoca esse método no cancelamento explícito. O Engine e suas ações Polkit permanecem inalterados. `build/polkit-fix.sh` fixa versões e hashes, compila da fonte em ordem, verifica ELF/dependências e gera manifesto; `build/build-stage4.sh` chama a função no staging, sem modificar o rootfs de origem. `build/build-qa-live.sh` aplica somente ao root gráfico QA um overlay binário fixado por hash, mantendo payload assinado e VDB histórico. Esse overlay não é mecanismo de produção. ISO QA v2 construída, transferida e homologada nos três cenários reais, sem substituição manual de binários; contadores de escrita e descarte zerados nos dois discos no ensaio completo. Core/Full futuras ainda não reconstruídas com a correção. Ver `docs/qa-polkit-02.4.md` para evidências, hashes e limites.
