# ROADMAP.md — PrataOS

**Consolidação inicial: 05/12/2026. Última atualização: 07/12/2026 (02.8 concluída em VMware).** Este roadmap substitui o planejamento de reconstrução do zero, não os contratos e critérios detalhados existentes em `docs/`.

## 1. Objetivo e operação

Entregar primeiro a ISO Full com KDE Plasma, instalação offline, recuperação e instalador próprio. Depois homologar o hardware físico, estabilizar o primeiro boot e otimizar com evidências. Não condicionar a primeira Full a uma migração do builder, a um rebuild Zen 3 integral ou ao desenvolvimento dos seis pilares.

Estados: `validado` = critérios do checkpoint satisfeitos no ambiente e escopo registrados; `operacional` = utilizável ou encerrado administrativamente, com limitações e pendências explícitas (não equivale a homologação); `parcial` = implementação ou evidência incompleta; `em execução` = trabalho efetivamente iniciado; `pendente` = ainda não demonstrado; `bloqueado` = depende de decisão, autorização ou recurso. Atualizar somente com evidências novas. Cada ID deve permanecer estável. Os registros de 05/12 são históricos; a atualização de 06/12 usa os resultados de QA e os logs apresentados pelo operador, não uma nova inspeção integral do checkout.

O operador pode dizer apenas: **“Execute o próximo checkpoint pronto do ROADMAP.md.”** O agente consulta primeiro o checkpoint ativo indicado abaixo, verifica as dependências e o estado real do checkout e seleciona a próxima tarefa autorizada da frente prioritária. Se houver tarefa em execução, não a reinicia nem inicia outra por conta própria. Se houver bloqueio, registra-o e solicita decisão antes de mudar de frente; não executa automaticamente passos privilegiados. A frente Installer conserva os IDs e critérios detalhados de `docs/prata-installer-v0.2.md`. Um responsável por frente; o mesmo arquivo não deve ser editado simultaneamente por agentes distintos. Não iniciar builds concorrentes na Builder, mesmo com locks distintos; não criar commits, modificar releases publicadas, elevar privilégios ou gravar em discos físicos sem autorização explícita. Preservar `AGENTS.md` e os contratos normativos. O agente deve reportar o resultado real e registrar limitações; não confundir build, integridade e homologação funcional.

### 1.1. Ponto de retomada (07/12/2026)

- **Decisão de composição Full (07/12/2026):** excluir Gamescope completamente da distribuição v1.0 (pacote, sessões/wrappers e extensões Flatpak distribuídas). Manter KWin Wayland, Steam/Proton, GameMode e MangoHud. Os registros C01/C02 abaixo continuam históricos; a nova Full deve passar o gate de ausência antes da publicação. Core E6 e demais releases existentes permanecem imutáveis. Validação do novo build e ensaios físicos pendentes; não reabrir 02.8.

- **Frente prioritária:** Installer v0.2. 02.3–02.8 concluídas no escopo descrito em `docs/homologacao-core-02.8.md`; 02.4 formalmente encerrada por decisão do operador, sem apagar as limitações históricas de evidência. Não reabrir etapas concluídas por padrão.
- **Próximo checkpoint funcional:** 02.9 (recusas sem gravação), seguido de 02.10 (interrupção e recuperação); depois integração Full 03.1–03.6. A instalação Core E6 em VMware terminou com sete fases, boot K1 sem ISO, login e oito subvolumes montados; preservar a VM de referência.
- **Frente documental/UX solicitada pelo operador:** consolidar evidências e levantar requisitos da identidade visual e tela SDDM para v1.0. Nenhum tema aprovado ou implementação visual autorizada nesta atualização. Consultar backlog e §6; não substituir os gates funcionais.
- **Frente secundária:** C02.1 permanece parcial; congelar o escopo Full antes de integrar sua mídia. C03 tem evidência parcial da candidata via ISO integrada E6; a mídia original, apps, rede, áudio e recusas ainda exigem os ensaios previstos.
- Pendências de release: empacotamento reproduzível (incluindo dosfstools), política Live sem senha adicional com isolamento e testes negativos, persistência do teclado, UX/Setup, Full e hardware físico. Não promover a mídia de QA a release.

## 2. Baseline a preservar

| Componente | Estado documentado | Limite da evidência |
|---|---|---|
| Builder e rootfs separado | validado | VMware; flags genéricas `-O2 -pipe`; não é build totalmente reproduzível |
| Toolchain, systemd, multilib | validado | C 32/64 bits e Rust; snapshot Gentoo fixado posteriormente |
| KDE Plasma 6.7.6 / Wayland / XWayland | validado | Testing K1; Mesa llvmpipe, não RTX física |
| PipeWire/WirePlumber | validado | tom de teste em HDA virtual; áudio físico não validado |
| Firefox, ArtCraft, Steam Flatpak | parcial | Firefox e ArtCraft abriram; Steam chegou ao login; Proton e jogos não testados |
| K0 e K1 6.18.65 | validado | boot UEFI em Testing |
| K2 e NVIDIA Open 595.112.07 | parcial | empacotamento, vermagic, firmware e libs 32/64 verificadas; boot e GPU física pendentes |
| Btrfs / ESP / recuperação | validado | checkpoint, rollback e recuperação em VMDK descartável, preservando @home |
| Core publicada original / Stage 4 (04/12) | operacional | 833 registros, 10 apps; imutável em `artifacts/iso/`; instalação offline e boot K1 históricos; regressão 03.5 pendente. 818 era a contagem do manifesto anterior, não desta mídia. |
| Core candidata (05/12) | operacional | 828 registros, 9 apps, sem Kate; payload instalado pela ISO integrada E6, boot K1 e login aprovados; C03 parcial; `artifacts/iso/new.20261205/`. |
| Core integrada QA E6 (07/12) | validado | Instalação offline e boot K1 em VMware; não é release. SHA-256 e limites em `docs/homologacao-core-02.8.md`. |
| Full candidata de engenharia (05/12) | operacional | 853 registros; build e integridade aprovados em C02; sem homologação funcional e sem integração definitiva do Installer; `artifacts/iso/new.20261205-full/`. |
| ISO Live gráfica QA v2 (06/12) | validado | ISO QA v2 construída, transferida e homologada nos três cenários reais, sem substituição manual de binários; contadores de escrita e descarte zerados nos dois discos no ensaio completo. Core/Full futuras ainda não reconstruídas com a correção. |
| ISO Recovery | validado | boot independente e contrato de recuperação em VM; regressão com a release Full pendente |
| Installer v0.1 | validado | PoC visual aprovada, 56 goldens; sem instalação real pela PoC |
| Installer v0.2 | parcial | Rota real Core validada até 02.8; 02.9 e 02.10 pendentes. |
| Prata Setup / Zen 3 / K3 | pendente | não demonstrados como entregas finais |

Fontes: `docs/fase-02-sistema-raiz.md`, `fase-03.md`, `fase-04-kernels.md`, `fase-05-nvidia-k2.md`, `fase-06-plasma-steam-testing.md`, `contrato-armazenamento-recuperacao.md`, `fase-13-stage4-iso-core.md`, `fase-13-qa-vmware-setup.md`, `prata-installer-v0.1.md`, `prata-installer-v0.2.md` (caminhos dentro de `docs/`).

## 3. Fase A — Retomada e preservação do baseline

| ID | Estado atual | Checkpoint e aceite |
|---|---|---|
| A01 | validado | Inventário somente leitura concluído em 2026-12-05: Git (master, HEAD 35ba4d0, 28 arquivos modificados — a maioria CRLF→LF; 4 novos não rastreados), frentes ativas (Installer v0.2 + baseline A02–A06), scripts/testes/manifestos/releases inventariados, Builder/Testing localizadas sem iniciar, artefatos ausentes e conflitos registrados. Installer avançou no working tree após a documentação (02.1/02.2). Nenhum build ou cópia. |
| A02 | validado | Procedência inventariada em 2026-12-05: SHA-256 do Stage 4/ISO Core/Recovery (artefatos, OK), kernels K0/K1/K2 e NVIDIA K2 (manifests, OK), amostras de binpkgs (toolchain/graficos/KDE/navegador/flatpak, OK). Conflitos registrados: manifestos commitados (30ee478) divergem dos artefatos reconstruídos em 17:50; stage4.manifest (project=30ee478) ≠ manifests/fase-13-stage4.txt (project=3c206283); fase-13-stage4-packages.txt (818) ≠ installed-packages.txt (833); artefato contém Kate (10 apps) e o código atual tem 9 apps; docs dizem rebuild pendente. Nenhum rebuild. |
| A03 | validado | Lista Core canônica decidida pelo operador em 2026-12-05: 9 apps, sem Kate. Código/testes verificados consistentes (`packages/fase-03-grupos.txt`, `build/build-packages.sh`, `tests/media/check-stage4.py` — 9 apps, nenhum Kate). BL-001 (97ea0ec), Flatpak (flag X + `=sys-apps/flatpak-1.18.4`) e uinput (`steam-input.conf`) confirmados em config/ e build-stage4.sh. Manifestos regenerados em A04. Docs QA obsoleta (10 apps) registrada. |
| A04 | validado | Nova revisão Core construída na Builder (5 dez 2026): Kate removida do rootfs (kate, kate-addons, kate-common, kate-lib, threadweaver), 9 apps Core presentes, auditoria de higienização e presença de apps (check-stage4.py) OK, checksums verificados. Artefatos publicados (artifacts/iso/) preservados integralmente. Manifestos regenerados para os artefatos publicados. |
| A05 | operacional | Validações históricas registradas (instalação VMware, boot sem ISO, KDE Plasma, apps, internet, criação de usuário — 04/12/2026). Artefatos da nova revisão recuperados da Builder (5 dez 2026): Core ISO completa (4 833 705 984 bytes), Recovery ISO (620 945 408 bytes) e stage4.tar.zst (3 164 669 380 bytes) — hashes validados contra os manifestos originais A04 (SHA256SUMS e stage4.sha256, ambos OK; `stage4.manifest`, `installed-packages.txt`, `core.eltorito`, `recovery.eltorito` conferidos byte a byte). Regressão essencial da nova revisão re-executada: check-stage4.py OK (9 apps, sem Kate), zstd -t OK, tar -tf OK (Kate ausente), manifesto project=35ba4d0, 828 registros. **Pendências transferidas** (não aprovadas, não executadas): UEFI boot da nova ISO Core, recusa de payload adulterado, instalação offline, boot sem ISO, login, apps/BL-001, DHCP/DNS/HTTPS, áudio → C03 (homologação da nova Core); 03.5 continua sendo regressão da Core publicada original e 03.3/03.4 são da Full. |
| A06 | operacional | Avaliação das melhorias do novo builder (M03/M04) realizada em 2026-12-05. ADOTAR: preflight somente leitura (`build/preflight.sh`, `--full` para hashes), orquestrador fino (`Makefile`), flock em `build/build-packages.sh` e `build/build-media.sh`. ADIAR: runner/orquestrador com lógica nova, PGO/LTO, sched_ext, perfis zen3 no Builder (aguardam E02/hardware físico), QEMU/OVMF. DESCARTAR: substituição do Builder/WSL2 por runner do protótipo novo; rebuild de ISOs/binpkgs por melhoria cosmética; reescrita de manifestos. Testes executados: `bash -n` nos 3 scripts, `make preflight` (exit 0), guards de uso do Makefile, `build-packages.sh` com grupo inválido (recusa). **Pendência transferida:** regressão de build na Builder (flock em build-packages.sh/build-media.sh) → C02 (próximo build na Builder). **Achado (corrigido em A05):** `artifacts/iso/new.20261205/SHA256SUMS` stale e Recovery ISO não copiada — resolvidos com a recuperação dos artefatos da Builder (manifesto original A04 restaurado, checksums revalidados). Nenhum checksum foi regenerado para aceitar arquivos inconsistentes. |

**Milestone A — operacionalmente concluída (2026-12-05).** A01–A06: baseline preservado e inventariado, nova revisão Core verificada estaticamente (artefatos completos, hashes contra manifestos A04, regressão essencial), melhorias de infraestrutura adotadas (preflight, Makefile, flock). Pendências transferidas (não aprovadas): homologação em VM da nova Core → C03 (separada de 03.5 e de 03.3/03.4); regressão completa de build-packages.sh (flock) → C02 (locks validados em C02; regressão de build completa pendente). Não declarar os testes não executados como aprovados.

**C01/C02 — operacionais (2026-12-05).** Manifesto Core/Full definido (Full = Core + gamescope/gamemode/mangohud/libsdl2/mpv; IA local não incluída por padrão; Blender/Lutris/OBS excluídos; DXVK/VKD3D-Proton não duplicados). Stage 4 Full e mídia Live Full gerados e verificados estaticamente na Builder (853 pacotes, Stage 4 3,18 GB / 10,99 GB descompactado / 489 675 arquivos, ISO Full 4,85 GB, ISO Recovery 0,62 GB, SHA256SUMS OK, zstd -t OK, check-stage4.py OK). Artefatos em `artifacts/iso/new.20261205-full/`. Não declarar homologação da Full sem a Fase C (03.3/03.4/03.5).

**Auditoria estática da Full (2026-12-05) — operacional, sem novas compilações.**

- **Kernels K0/K1/K2:** todos 6.18.65, flavors distintos (dist-bin / prata-k1 / prata-k2), initramfs coerente com o propósito (K0: live/recuperação, dracut btrfs+usb-storage+xhci_pci+mptspi+vmw_pvscsi+ahci, sem microcode/NVIDIA; K1: virtual, dracut btrfs+mptspi+vmw_pvscsi+ahci, sem microcode/NVIDIA; K2: físico, dracut early-microcode AuthenticAMD + NVIDIA force-drivers nvidia/nvidia_modeset/nvidia_drm + firmware gsp_ga10x/gsp_tu10x + modprobe.d/90-prata-nvidia-k2.conf). Módulos NVIDIA em updates/nvidia/ (nvidia.ko, nvidia-drm.ko, nvidia-modeset.ko, nvidia-peermem.ko, nvidia-uvm.ko) — mesmo kernel (6.18.65-gentoo-prata-k2). Contagem: K0 6000 arquivos, K1 4242, K2 4968.
- **Controles Xbox:** xpad.ko presente em K0 e K1 (CONFIG_JOYSTICK_XPAD=m); K1/K2 configs confirmam CONFIG_JOYSTICK_XPAD=m, CONFIG_JOYSTICK_XPAD_FF=y, CONFIG_JOYSTICK_XPAD_LEDS=y, CONFIG_RC_XBOX_DVD=m. Udev: 60-game-input.rules (85 regras, Xbox One Elite 2 045E:0B22 + DualShock/DualSense/Valve/VR), 60-game-vr.rules. steam-input.conf (uinput) presente. game-device-udev-rules-20260625 instalado. gamemoded + polkit rules + limits.d/10-gamemode.conf + sysusers.d/gamemode.conf.
- **Gamescope/GameMode/MangoHud + Steam Flatpak:** Steam Flatpak (com.valvesoftware.Steam 1.0.0.87, Freedesktop Platform 26.08, i386 compat) presente com desktop file e actions. gamescope 3.17.0 (+ gamescopectl, gamescopereaper, gamescope-type, libVkLayer_FROG_gamescope_wsi_x86_64.so, scripts Steam Deck). gamemoded 1.8.2 (+ gamemodelist, gamemoderun, systemd user service dbus-activated, polkit rules, limits.d). mangohud 0.8.4 (+ libMangoHud.so/opengl/shim, LD_PRELOAD wrapper). Integração prevista: gamemoderun/mangohud/gamescope como wrappers do Steam Flatpak (nível de usuário, não embutido no stage4); funcionamento no sandbox, overlays, controle de sessões e desempenho ainda não demonstrados.
- **K2 e módulos NVIDIA no payload:** k2-nvidia.tar.zst (621 MB, 109 MB initramfs) contém K2 kernel + initramfs + módulos NVIDIA em updates/nvidia/. nvidia-k2 bundle (755 MB) contém binpkgs (nvidia-drivers-595.112.07-r2-1.gpkg.tar + egl-*), profile (graphics.conf VIDEO_CARDS=nvidia, modprobe.conf, package.use, package.license, package.mask, install-profile.sh) e install.sh (offline, sha256sum --strict -c SHA256SUMS). ISO Full /prata contém gentoo-prata-full-stage4.tar.zst + k0.tar.zst + k1.tar.zst + nvidia-k2-595.112.07.tar + SHA256SUMS (verificado).
- **Rastreabilidade das alterações não commitadas:** build/build-stage4.sh (PRATA_PROFILE/PRATA_SOURCE_ROOT/PRATA_MEDIA_WORK), build/build-media.sh (PRATA_PROFILE/PRATA_MEDIA_WORK/PRATA_MEDIA_RELEASE + flock), build/build-packages.sh (flock, A06), docs/fase-13-full-manifest.md (novo), ROADMAP.md (C01/C02). Alterações de A06 (Makefile, build/preflight.sh) não usadas no build Full. Outros arquivos modificados (docs/*, manifests/*, tests/*, installer/*) são CRLF→LF pré-existentes, não usados no build Full. installer/engine/src/executor_events.rs (não commitado) é trabalho de outro agente — não tocado.
- **Pendências de homologação:** UEFI boot da Full, instalação offline, boot sem ISO, login, apps/BL-001, DHCP/DNS/HTTPS, áudio, jogos/FPS, CUDA — Fase C (03.3/03.4 para Full, 03.5 para Core original, C03 para nova Core) e Fase D (física). Homologação completa e integração definitiva da ISO Full aguardam a conclusão do instalador próprio (Fase B).

**Atualização de prioridade (07/12/2026):** ver §1.1. A 02.8 foi concluída; 02.9 é o próximo checkpoint funcional. C02.1 permanece parcial e depende de decisão de escopo e autorização.

## 4. Fase B — Instalador próprio v0.2 (frente prioritária)

**Estado: em desenvolvimento.**

Fonte normativa de detalhes: `docs/prata-installer-v0.2.md`. Preservar IDs originais, contratos D-Bus, UX v0.1, as 56 golden screenshots e os mecanismos de segurança. Não reiniciar os 18 incrementos históricos nem duplicar implementações existentes.

A infraestrutura de QA está operacional dentro do escopo demonstrado: SSH root na Builder pelo WSL2, SSH/SCP na Testing, Open VMware Tools na Testing, Windows-MCP e suporte multimodal com limitações (console convidado sem validação visual completa). Na Testing, `prataqa` possui sudo com senha apenas para os comandos de leitura de status e journal do Polkit autorizados; não é administração geral. Não incorporar essas permissões ou credenciais à release. A chave SSH da Builder é exclusiva do WSL2; preservar as chaves anteriormente autorizadas.

| ID Installer | Estado atual | Dependência/aceite resumido |
|---|---|---|
| 02.1 | validado | Leitura e validação dos eventos do executor em Rust. |
| 02.2 | validado | Ação Polkit de gravação independente da simulação. |
| 02.3 | validado | Chave oficial aprovada pelo operador; referência assinada da Core candidata, verificação positiva e recusa de referência alterada em WSL2, assinatura e payload validados no Gentoo Live E6. Fingerprint e manifesto em `docs/homologacao-core-02.8.md`. |
| 02.4 | operacional | Encerrada por decisão do operador; três resultados reais e contadores zerados documentados em `docs/qa-polkit-02.4.md`. Preservar limites (journal e contadores individuais da v2 ausentes); não reabrir automaticamente. |
| 02.5 | validado | Engine ligado ao executor autorizado, uso único, revalidação, credenciais protegidas; integração real comprovada em 02.8. Revisão sem TTL, plano interno com prazo para reivindicação inicial; após reivindicação, autenticação sem expiração por esse TTL. |
| 02.6 | validado | Fases e resultado D-Bus, isolamento e estados de falha/indeterminado testados; sete fases recebidas em 02.8. |
| 02.7 | validado | Qt/QML integrado, revisão e progresso homologados em QA; 5 suítes Qt aprovadas após E5C. Novas referências visuais e acessibilidade da release continuam em 1.0.4–1.0.5. |
| 02.8 | validado | 07/12/2026: ISO E6, payload Core oficial, instalação offline via UI em VMDK dedicado, sete fases, boot K1 sem ISO, login Plasma Wayland, 8 subvolumes e zero unidades systemd falhas. Ver `docs/homologacao-core-02.8.md`. |
| 02.9 | pendente | Recusas pela UI: confirmação ausente/incorreta (incluindo confirmação interna), disco inelegível ou trocado, assinatura inválida, autenticação negada/cancelada; executor não grava, contadores inalterados. |
| 02.10 | pendente | Interrupção durante deploy, lock/cleanup, sem falso sucesso; recusar destino parcialmente instalado e registrar recuperação. |

### 4.1. Microtarefas da 02.4

As subdivisões abaixo são operacionais e não substituem os IDs normativos do Installer.

| ID | Microtarefa | Estado |
|---|---|---|
| 02.4-A | Inventário e reaproveitamento | validado |
| 02.4-B | Análise dos scripts de QA | validado |
| 02.4-C | Disponibilidade do Live gráfico | validado |
| 02.4-D | Planejamento da ISO Live QA | validado |
| 02.4-E | Validação da confiança criptográfica | validado |
| 02.4-F | Verificação integral do payload original | validado |
| 02.4-G | Validação das dependências e da Builder | validado |
| 02.4-H | Implementação/revisão, bash -n, ShellCheck e teste do contrato D-Bus no WSL2; execução no Gentoo Live ainda pendente | validado |
| 02.4-I | Construção da ISO Live gráfica de QA, SHA-256 e entrada El Torito UEFI registrados | validado |
| 02.4-J | Transferir ISO e conferir SHA-256; boot UEFI em VM descartável, sessão Plasma/KWin/Wayland local ativa, SDDM, agente Polkit, serviço Engine/D-Bus e mídia protegida | validado |
| 02.4-K | Aprovar autenticação no diálogo real; simulação bem-sucedida e contadores do destino inalterados | validado |
| 02.4-L | Recusar autenticação no diálogo real; resultado de recusa e contadores inalterados | validado |
| 02.4-M | Cancelar no diálogo real; resultado de cancelamento e contadores inalterados | validado |
| 02.4-N | Consolidar evidências e encerramento | encerrado formalmente por decisão do operador; ressalvas de evidência preservadas |

| Subcheckpoint | Estado |
|---|---|
| N.1 — Auditoria | validado |
| N.2 — Integração | validado (build isolado e QA v2) |
| N.3 — Cliente Python | validado |
| N.4 — Binpkgs e manifestos | validado |
| N.5 — Regressão e persistência | validado no escopo QA |
| N.6 — Documentação | atualizada; consolidação de 07/12 preparada |
| N.7 — Encerramento | operacionalmente encerrado com ressalvas |

### 4.2. ISO Live gráfica de QA — histórico da primeira revisão

- Script dedicado: `build/build-qa-live.sh`.
- Configurações: `config/qa-live/`.
- Base: Stage 4 Core original de 04/12/2026.
- Kernel: K0.
- Ambiente: KDE Plasma/KWin/Wayland, SDDM e Polkit.
- Payload: Core original, integralmente verificado.
- Confiança: pacote assinado exclusivamente para QA.
- Construção: Gentoo Builder, reaproveitando pacotes compilados.
- Artefato independente: `gentoo-performance-qa-live-amd64.iso`.
- Local esperado na Builder: `/var/lib/gentoo-performance/qa-live/releases/gentoo-performance-qa-live-amd64.iso` (confirmar existência e hash no destino antes da transferência; log mostra geração no diretório temporário e hash final).
- SHA-256 final informado pelo build: `f1f65dee7a1280024dbf3b28b7f0dce5e126f7aa4b48874a0ccb976c1ced610e`.
- Tamanho informado: 3 786 320 setores ISO de 2048 bytes (7 754 383 360 bytes calculados; confirmar com `stat`). Entrada El Torito UEFI presente. Build concluído em 06/12/2026; não é evidência de boot.
- Log da Builder: `/var/lib/gentoo-performance/qa-source.ajDsHMJf/build-qa-live.log` (caminho derivado do comando executado; preservar e copiar como evidência).
- Fingerprint QA: `89C3621771AA3149D66DCD5EA8A849EFFCFEF511`; `gpgv` reportou assinatura válida de `Prata Core QA only`. Stage 4 original: `cb9f92b57ac195bd577540fda28be65bda9008ae3fe9bfb105161ad166054790`. Material de confiança QA não serve como confiança oficial.
- Operação histórica de transferência e boot concluída; a primeira revisão foi preservada. A revisão corrigida QA v2 está em `artifacts/iso/qa-live-polkit-v2/gentoo-performance-qa-live-amd64.iso`, SHA-256 `6a2a5254a7e01d5ca0156abd5c2bb770c7e1b4c8219a17d01e255ad7209d2ae3`, conferido no host. Ver `docs/qa-polkit-02.4.md` para evidências, hashes e limites.

Preservar as ISOs Core, Full e Recovery existentes. Não incorporar credenciais, chaves ou configurações exclusivas de QA às mídias de produção.

### 4.3. Critérios de aceite

A tarefa 02.4 somente será validada após comprovar os três resultados reais de autenticação Polkit em sessão Live gráfica local e ativa, com contadores de gravação inalterados em cada cenário. Usar exclusivamente destino de teste descartável, identificado e separado da mídia Live, sem discos físicos expostos; coletar identidade e contadores antes/depois (escritas concluídas e setores escritos; registrar descartes quando disponíveis), logs do Engine, cliente e agente Polkit. Não simular interação encerrando o Engine nem substituir o diálogo real por autoridade de teste. A ação de gravação permanece separada; nesta tarefa não lançar o executor real. Credenciais administrativas temporárias somente no ambiente QA, nunca em argumentos, logs ou release.

Aceite da Fase B: critérios completos da documentação v0.2, suíte Rust/Qt/Bash e evidência real da instalação autorizada, não apenas simulações.

A integração definitiva do instalador à ISO Full permanece condicionada à conclusão e aprovação da Fase B.

## 5. Fase C — Primeira ISO Full (Installer v0.3)

| ID | Estado atual | Checkpoint e aceite |
|---|---|---|
| C01 | operacional | Manifesto Core/Full definido em `docs/fase-13-full-manifest.md` (2026-12-05): Full = Core + gamescope/gamemode/mangohud/libsdl2/mpv (25 pacotes adicionais); Blender/Lutris/OBS excluídos; IA local NÃO incluída por padrão (opcional/posterior); DXVK/VKD3D-Proton não duplicados; Navegação herdada da Core (firefox-bin); Live de engenharia C02 = Core (sem novos pacotes); payload = Core + adicionais. O live definitivo de 03.2/03.3 inclui o desktop gráfico, Installer, Engine, D-Bus, Polkit e confiança oficial; a decisão histórica de não ampliar o live não se aplica a esses requisitos normativos. Core preservada como base. Tamanhos medidos em C02: instalado 10,99 GB, ISO Full 4,85 GB, mínimo ~25 GB (recomendado ~40 GB). |
| C02 | operacional | Stage 4 Full e mídia Live Full gerados e verificados estaticamente na Builder (2026-12-05). Full = Core + gamescope/gamemode/mangohud/libsdl2/mpv (25 pacotes adicionais, 853 registros). Excluídos: Blender, Lutris, OBS Studio, DXVK/VKD3D-Proton duplicado. IA local não incluída por padrão. MangoHud via GURU overlay local (3 pacotes: mangohud/imgui/implot, MIT). Locks A06 validados. Artefatos em `artifacts/iso/new.20261205-full/` (Stage 4 3,18 GB / 10,99 GB descompactado; ISO Full 4,85 GB; ISO Recovery 0,62 GB). SHA256SUMS OK; zstd -t OK; check-stage4.py OK. **Pendência:** regressão completa de build-packages.sh (flock) — não executada (sem recompilação Core). |
| C02.1 | parcial | Complementação funcional preparada em `docs/fase-13-full-manifest.md`; executar `emerge --pretend` na Builder, verificar USE/licenças e NTFS3, resolver política de serviços (Bluetooth available vs enabled) e instalação offline/ativação VMware-only de open-vm-tools no K1; não incluir corefonts por padrão (licença bloqueada), nem ferramentas de VM no K2. Validar integração Steam Flatpak com wrappers em ambiente apropriado. Se a complementação integrar a primeira Full, obter autorização, compilar pacotes necessários, reconstruir Stage 4/mídia candidata separadamente, verificar manifestos e integridade; caso contrário registrar adiamento explícito. Regressão completa do lock de build-packages.sh ainda pendente. |
| 03.1 | pendente | Após C02 e B, com payload Full selecionado e congelado (decisão C02.1 registrada): Engine/executor aceitam referência Full e recusam edição errada, adulteração e capacidade insuficiente antes de gravar. |
| 03.2 | pendente | Empacotar Installer/Engine, serviço D-Bus, Polkit, referência assinada e payload Full; manifesto da ISO. |
| 03.3 | pendente | Boot UEFI em Testing independente, Plasma Wayland live, Installer alcança Engine e protege a própria mídia. |
| 03.4 | pendente | Instalação offline pela UI em disco descartável autorizado, boot sem ISO até Plasma e conferência do manifesto Full. |
| 03.5 | pendente | Revalidar Core publicada original imutável (hash original, UEFI, instalação offline, boot). Não substituir pela revisão de 828 pacotes; C03 é complementar e independente. |
| 03.6 | pendente | Recovery publicada imutável; restaurar @root e ESP preservando @home. `fsck.fat -n` com ESP desmontada antes/depois, boot e registro de eventual marcador. |
| C03 | parcial | Instalação e boot K1/login do payload de 828 registros aprovados via mídia integrada E6 (02.8). Não equivale a boot da ISO candidata CLI original nem à homologação integral: adulteração, apps/BL-001, DHCP/DNS/HTTPS e áudio continuam pendentes; 03.5 independente. |

IDs 03.1–03.6 são os do Installer v0.3, com dependências sequenciais onde aplicável. **Gate Full funcional:** A05 e C01–C02 operacionais com suas evidências preservadas; B validada (inclusive 02.3); decisão de escopo C02.1 documentada e requisitos obrigatórios do payload final validados; 03.1–03.6 validadas em VM conforme critérios normativos; C03 encerra pendências da nova Core antes de promovê-la ou declarar a nova revisão homologada. Regressão completa do lock A06 deve ser executada antes de declarar a infraestrutura de build integralmente validada. Nenhum requisito de release obrigatório pode ser dispensado silenciosamente. Não declarar homologação física nem v1.0. Uma Full candidata de engenharia com CLI pode ser gerada antes da integração gráfica, se autorizada, mas deve ser rotulada como tal.

## 6. Fase D — Homologação física e v1.0

| ID | Estado atual | Checkpoint e aceite |
|---|---|---|
| D01 | bloqueado | Após Full em VM: autorização explícita, backup externo verificado, disco dedicado vazio identificado, política Secure Boot decidida e plano de retorno. Inventário real de CPU flags, NVMe, NIC, áudio e RTX. Nenhuma gravação física sem gate. |
| D02 | pendente | K2 em hardware alvo, firmware/microcódigo, NVIDIA/DRM/KMS/Wayland, Vulkan e libs 32/64, vídeo, áudio, rede, USB, 1080p/144 Hz e K0 fallback. Testar estabilidade e reboot; registrar logs. |
| D03 | pendente | Steam/Proton e jogos reais selecionados; validar frame times e GPU/VRAM. Teste de render e IA apenas com cargas e apps aprovados; não instalar CUDA toolkit automaticamente. |
| D04 | pendente | Atualização real de kernel e par NVIDIA compatível, snapshot pré-atualização, teste de fallback e recuperação. Sem perda de dados; manifesto e logs. |
| 1.0.1 | pendente | Prata Setup cria conta com home/permissões; senha fora de logs e argumentos; retomada idempotente sem duplicar conta ou marcar sucesso indevido. |
| 1.0.2 | pendente | Integrar Setup ao primeiro boot e ao SDDM; retomada após falha; após conclusão e reboot não reaparece; release sem credenciais temporárias de QA. |
| 1.0.3 | pendente | Login real via SDDM com senha criada no Setup; Plasma Wayland local, home gravável, login funcional após reboot. |
| 1.0.4 | pendente | Installer e Setup no snapshot fixado, render por software/acelerado, acessibilidade e navegação Tab/Shift+Tab a 640 × 360; foco e erros distinguíveis. |
| 1.0.5 | pendente | Comparador oficial contra 56 goldens; mudança visual somente com evidência e aprovação específica. |
| 1.0.6 | pendente | Matriz e relatório de release com versões, instalação, falhas, recuperação, primeiro login, regressão visual e limitações; pendências impedem declarar v1.0 concluída. |

**Pendências v1.0 registradas em 07/12:** política de autorização do Live sem senha adicional (proposta, requer análise de ameaça e testes de abuso), composição permanente de dosfstools e checks pré-build, persistência do layout, identidade visual/SDDM (requisitos a definir com o operador). Ver `docs/backlog-instalacao.md`. O Setup não foi validado pelo login da conta criada no Installer.

Setup pode avançar em paralelo com homologação física, sem tocar no mesmo checkout/arquivos concorrentes. Gate v1.0: critérios do Installer v1.0 e Full aprovados, limitações explicitadas. Para declarar release homologada no hardware alvo, D01–D04 também precisam passar. Dual boot, LUKS2 e restauração em SSD substituto continuam fora do fluxo inicial.

## 7. Fase E — Desempenho mensurável (após baseline Full)

| ID | Estado atual | Checkpoint e aceite |
|---|---|---|
| E01 | pendente | Baseline físico estável e workloads autorizados: medição repetível de jogos, IA, navegação, render e responsividade; publicar protocolo, dados brutos e variabilidade. Windows como comparação opcional; não alegar superioridade sem controle. |
| E02 | pendente | Perfis de CPU generic e zen3 experimental, CPU flags reais e compilação seletiva; teste de instruções no ambiente executor, ABI, multilib, boot e recuperação. Não reativar znver3 na VM incompatível. |
| E03 | pendente | Kernel K2 candidato, AMD P-State, latência e serviços: uma alteração por vez, comparação com baseline, sem regressão de boot, GPU, estabilidade ou segurança. K0 intacto. |
| E04 | pendente | PGO/LTO seletivos por pacote e carga; fixar ferramenta e perfil, medir ganho versus custo e regressões. Não recompilar mundo sem benefício. |
| E05 | pendente | Validar cada candidato em testes de duração, energia/temperatura e workloads mistos; aprovar limites e incorporar apenas melhorias demonstradas. |
| E06 | pendente | K3 personalizado, adiado até D01–D04 e E01: inventário físico real, config do K2 como referência, Ryzen 7 5700X (Zen 3), MSI B550M PRO-VDH, RTX 5060 Ti 16 GB, Fanxiang S660 NVMe; confirmar controladores USB/rede/áudio, firmware e demais requisitos do hardware. Compilar localmente, remover seletivamente drivers/subsistemas não utilizados, preservar Steam/Proton, IA, containers, armazenamento, segurança e compatibilidade necessária. Comparar com K2 em boot, estabilidade, desempenho e regressões; preservar K0 e K2 como fallback independente. Não presumir ganho pela simples redução de módulos. |

## 8. Fase F — Seis pilares de integração

Todos são linhas de evolução, não funcionalidades já presentes. Primeiro use recursos upstream e instrumentação; código próprio só quando houver lacuna medida. Reliability by Design começa no baseline e continua nas demais fases.

| ID | Pilar / objetivo | Aceite de cada protótipo |
|---|---|---|
| F01 | Semantic Scheduling | Classes explícitas de carga; systemd/cgroups v2 e EEVDF antes de sched_ext; verificar justiça, latência e fallback em workloads concorrentes. |
| F02 | Adaptive Resource Management | PSI, memória, I/O e CPU; testar pressão, OOM, histerese e ausência de oscilação; preservar tarefas e serviços críticos. |
| F03 | Low-Copy Architecture | Medir cópias CPU/GPU e buffers; testar DMA-BUF/PipeWire/Vulkan quando suportado, sincronização correta e fallback sem corromper dados. |
| F04 | Latency-First Desktop | Instrumentar KWin, entrada, frame pacing, PipeWire; comparar p95/p99 e underruns sob carga; não sacrificar estabilidade. |
| F05 | Profile-Guided System Optimization | Automatizar seleção de candidatos PGO/LTO e perfis de carga a partir de E01/E04; medir, versionar e permitir reversão. |
| F06 | Reliability by Design | Integrar health checks e recuperação, validar falhas injetadas, updates, rollback e isolamento; decisões de política auditáveis. |

Dependências: E01 antes dos experimentos; F01–F05 começam isoladamente e só integram após aceites individuais; F06 acompanha todas. Antes de promover protótipos, exigir critério numérico acordado, regressão e rollback. Serviços próprios em Rust são opção futura, não obrigação.

## 9. Registro de execução

Atualizar estado atual nas tabelas apenas com evidência e acrescentar uma linha curta por checkpoint encerrado. Não marcar subtarefas históricas como refeitas se apenas foram inventariadas.

**Leitura do histórico:** os registros de 05/12 abaixo preservam o estado observado naquele momento, inclusive menções a Builder offline, `sudo` ausente, conflitos de manifestos, Core sem rebuild e ausência de Full. Não são instruções vigentes. A partir de 06/12, a nova Core de 828 registros é candidata separada, C03 recebe sua homologação funcional e 03.5 mantém o sentido normativo original; a Full C02 é candidata de engenharia. O número de aplicativos da Core original (10, com Kate) difere da lista canônica atual (9, sem Kate); o registro A05 que menciona 10 apps no commit de correção conflita com A03 e não deve ser usado como prova da lista atual.

| Data | ID | Estado | Evidência (commit/log/artefato) | Limitações / próximo |
|---|---|---|---|---|
| 2026-12-05 | planejamento | pendente | documentação histórica consolidada | A01; estado do código atual ainda não inspecionado |
| 2026-12-05 | A01 | validado | inventário somente leitura do checkout (ver abaixo) | A02; conflitos de manifestos e lista Core pendentes |
| 2026-12-05 | A02 | validado | procedência dos artefatos conferida contra manifests e snapshot (ver abaixo) | A03; conflitos de manifestos e lista Core pendentes |
| 2026-12-05 | A03 | validado | lista Core canônica (9 apps, sem Kate) decidida e consistência verificada (ver abaixo) | A04; manifestos stale para regenerar |
| 2026-12-05 | A04 | validado | Nova revisão Core construída na Builder: Kate removida (5 pacotes), 9 apps Core, check-stage4.py OK, checksums OK; artefatos publicados preservados; manifestos regenerados | A05; artefatos novos em releases.new.20261205/ na Builder |
| 2026-12-05 | A05 | operacional | Validações históricas registradas (04/12/2026); artefatos da nova revisão recuperados da Builder (Core ISO 4,83 GB, Recovery ISO 620 MB, stage4 3,16 GB) e validados contra manifestos A04 (SHA256SUMS/stage4.sha256 OK; manifesto/installed-packages/eltorito conferidos); regressão essencial re-executada (check-stage4.py OK, zstd -t OK, tar -tf OK, 828 registros); homologação em VM transferida para 03.5/03.3/03.4 (não executada, não aprovada) | Fase C; 03.5/03.3/03.4 (homologação Full/Core em VM) |
| 2026-12-05 | A06 | operacional | Melhorias de infraestrutura adotadas e testadas somente leitura (preflight, Makefile, flock); regressão de build na Builder transferida para C02 | Fase C; C02 (próximo build na Builder) |
| 2026-12-05 | Milestone A | operacional | A01–A06 concluídos operacionalmente; pendências explícitas transferidas para Fase C (ver A05/A06) | Fase C; C01 (manifesto Core/Full) |
| 2026-12-05 | C01 | operacional | Manifesto Core/Full definido (`docs/fase-13-full-manifest.md`): Full = Core + jogos + produção multimídia; IA local não incluída por padrão; tamanhos estimados (instalado ~12,5–14,5 GB, ISO ~6,5–8,0 GB, mínimo ~25 GB); separação live/payload | Aprovação do operador; C02 (Stage 4 Full) |
| 2026-12-05 | C02 | operacional | Stage 4 Full e ISO Full gerados e validados na Builder: 853 pacotes (Core 828 + 25), Stage 4 3,18 GB / 10,99 GB descompactado / 489 675 arquivos, ISO Full 4,85 GB, ISO Recovery 0,62 GB, SHA256SUMS OK, zstd -t OK, check-stage4.py OK. MangoHud via GURU overlay local. Regressão completa de build-packages.sh (flock) pendente. | Fase C (03.3/03.4/03.5); Fase D (física) |
| 2026-12-05 | C02.1 | parcial | Complementação funcional da ISO Full (correções finais): USE flags verificados contra ebuilds (gpl restaurado, x264/x265 habilitados, fdk explicitamente desabilitado — build GPL-2+ redistribuível, AAC nativo, NVENC/NVDEC via nvenc); x264 restaurado em gst-plugins-meta; política de serviços declarativa distingue unidades de sistema e de usuário (NetworkManager/bluetooth/sshd/udisks2 vs pipewire/pipewire-pulse/wireplumber/gamemoded); auto-mount nativo do Plasma (kded_device_automounterrc — removível apenas, sem auto-exec, sem partições internas/protegidas); EDITOR=nano; bash-completion interativo; open-vm-tools K1-only + VMware-only; perfis Core e Recovery não afetados (full-complete e políticas declarativas instalados APENAS no perfil Full). `emerge --pretend` NÃO executado (Builder offline, Testing em execução). check-stage4.py OK. Nenhum Stage 4/ISO reconstruído. | Builder (emerge --pretend); Fase C (03.3/03.4); 03.5 |
| 2026-12-05 | Auditoria estática Full | operacional | Auditoria estática (sem novas compilações): kernels K0/K1/K2 (6.18.65, flavors distintos, initramfs coerente), controles Xbox (xpad.ko em K0/K1, CONFIG_JOYSTICK_XPAD=m em K1/K2, udev 60-game-input.rules 85 regras), Gamescope/GameMode/MangoHud + Steam Flatpak (binários, polkit, limits.d, sysusers, systemd user service, LD_PRELOAD wrapper, scripts Steam Deck), K2 + NVIDIA (k2-nvidia.tar.zst com módulos updates/nvidia/, nvidia-k2 bundle com binpkgs + profile + install.sh), rastreabilidade das alterações não commitadas. Pendências de homologação registradas. | Fase C (03.3/03.4/03.5); Fase B (instalador próprio) |
| 2026-12-05 | QA05 | validado | Pendências concluídas: SCP validado (arquivo temporário transferido via scp, cat verificado, removido); permissões: prataqa (uid 1001) sem sudo/administração (sudo não instalado); teclado dentro do console VMware validado com operação não destrutiva (Tab entregue ao console, cursor movido) — Escape entregue anteriormente; serviços vmtoolsd e vgauthd active+enabled (verificados via systemctl); AGENTS.md atualizado com capacidades validadas e limitação de screenshots. Controle estrutural do console VMware: foco via taskbar, Snapshot enumera janelas/elementos, Move/Click OK, menu View aberto e fechado. | Suporte multimodal validado visualmente 2026-12-05: Screenshot retorna imagem consumível; console Gentoo Testing interpretado visualmente (janela VMware Workstation em primeiro plano via taskbar; menus File/Edit/View/VM/Tabs/Help; abas Gentoo Builder/Gentoo Testing; área de console preta — VM sem display ativo; barra de status inferior com dica de input Ctrl+G). Teclado validado estruturalmente, sem confirmação visual do recebedor. VM Testing foi iniciada via vmrun (autorização do operador). |

| 2026-12-06 | Infraestrutura QA | validado | SSH root Builder pelo WSL2 retornou `root`/`gentoo-builder`; reboot normal e consulta posterior bem-sucedida; Testing SSH/SCP previamente validados; sudo restrito a leitura do Polkit com senha; 231 GiB livres e 21 GiB RAM na Builder | Windows-MCP e multimodal com limitações; interação gráfica Live ainda pendente |
| 2026-12-06 | 02.4-A | validado | Inventário e reaproveitamento do harness e artefatos existentes | Não reiniciar incrementos históricos |
| 2026-12-06 | 02.4-B | validado | Análise estática do harness e dos resultados esperados | Testes anteriores não substituem cancelamento real pelo operador |
| 2026-12-06 | 02.4-C | validado | Análise das mídias existentes: Live original não fornece a sessão Plasma gráfica exigida | Sessão na ISO QA ainda a testar |
| 2026-12-06 | 02.4-D | validado | Plano de ISO QA independente, Stage 4 original e K0 | Sem alteração de releases de produção |
| 2026-12-06 | 02.4-E | validado | `gpgv` confirmou assinatura de Prata Core QA only; fingerprint `89C3621771AA3149D66DCD5EA8A849EFFCFEF511` | 02.3 permanece bloqueada |
| 2026-12-06 | 02.4-F | validado | Payload original extraído e conferido; digest da referência `fe84288e11757d799119ebd7b0d40405f6ac9377b4f5f34df5f55e4b418cce86`; seis hashes dos insumos conferidos antes do build | Não extrapolar a confiança para Core nova/Full |
| 2026-12-06 | 02.4-G | validado | Builder acessível; catalyst, grub-mkrescue, xorriso, mksquashfs, dracut, zstd, dmsetup e gpgv presentes; espaço acima de 35 GiB | Dependências de runtime a validar no Live |
| 2026-12-06 | 02.4-H | validado | `bash -n` e ShellCheck aprovados; `check-inventory-dbus.sh` passou no WSL2 com Engine descompactado (4 dispositivos, live=False, caminho arbitrário e StartTest em sessão recusados, ações Polkit separadas) | Não comprova execução no Gentoo Live ou diálogo real |
| 2026-12-06 | 02.4-I | validado | Build `build/build-qa-live.sh` concluído; seis insumos e quatro arquivos do payload OK, assinatura QA válida, K0/initramfs OK, SquashFS 463183/463183, grub-mkrescue/xorriso OK, El Torito UEFI, SHA-256 `f1f65dee7a1280024dbf3b28b7f0dce5e126f7aa4b48874a0ccb976c1ced610e` | 02.4-J: verificar publicação/cópia e boot em VM; não aprovar 02.4 integralmente |

### A01 — evidência de inventário (2026-12-05, somente leitura)

- **Git:** branch `master`, HEAD `35ba4d0` (2026-12-05). 28 arquivos modificados; a maioria é CRLF→LF (`--ignore-cr-at-eol` sem diff real). Conteúdo real: `AGENTS.md` (reescrita do usuário, preservada), `docs/prata-installer-v0.2.md` (02.1/02.2 marcados concluídos), `installer/engine/src/{authorization.rs,dbus_tests.rs,main.rs}`, `installer/interfaces/polkit/org.prataos.installer.policy` (ação `write`), `tests/engine/check-inventory-dbus.sh`. Não rastreados: `ARCHITECTURE.md`, `MIGRATION.md`, `ROADMAP.md`, `installer/engine/src/executor_events.rs`. Nenhum commit novo; nada commitado nesta etapa.
- **Frentes ativas:** Installer v0.2 (02.1/02.2 concluídas no working tree; 02.3 bloqueada; 02.4 próxima tarefa). Milestone A operacional (A01–A06); C01/C02 operacionais; C02.1 parcial (complementação funcional preparada e corrigida, não compilada). Próximo: `emerge --pretend` na Builder (Builder offline); Fase C (03.3/03.4) e revalidação Core (03.5).
- **Scripts:** `build/` (16: bootstrap, rootfs, packages, kernel, stage4, media, nvidia-k2, check-cpu-target, core-release-trust, install/package), `installer/` (engine Rust + interfaces D-Bus/Polkit + storage/install scripts), `tests/` (engine, media, rootfs, boot, desktop, graphics, storage), `apps/prata-installer/` (QML/C++ + goldens).
- **Manifestos:** 17 arquivos; `gentoo-repository.lock` fixa snapshot `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`. Conflito: `manifests/fase-13-media-sha256.txt` (stage4 `9167267a…`, ISO Core `e564611e…`, Recovery `be2a7fcd…`) diverge de `artifacts/iso/SHA256SUMS` (stage4 `cb9f92b5…`, ISO Core `c1c970a0…`, Recovery `af1acc6a…`). `artifacts/iso/stage4.manifest` (`project=30ee4785…`) diverge de `manifests/fase-13-stage4.txt` (`project=3c206283…`). Registrar para A02; não reconstruir.
- **Releases/artefatos:** sem tags Git. `artifacts/iso/`: ISO Core (4,85 GB), ISO Recovery (621 MB), Stage 4 (3,18 GB), ISO mínima de instalação (1,05 GB, 03/12). `artifacts/kernels/`: K0/K1/K2 (`.tar.zst`). `artifacts/nvidia-k2/`: 595.112.07 (`.tar`). `artifacts/binpkgs-fase03/`: 2,0 GB. `artifacts/vms/`: gentoo-builder (12 vCPU, UEFI, VMDKs), gentoo-testing (8 vCPU, UEFI), mais gentoo-iso-virtual-qa e prata-v02-core-disk-qa (VMDK de QA).
- **Builder/Testing localizadas, não iniciadas:** `artifacts/vms/gentoo-builder/gentoo-builder.vmx` (12 vCPU, UEFI, 300 GiB) e `artifacts/vms/gentoo-testing/gentoo-testing.vmx` (8 vCPU, UEFI, 100 GiB). Nenhum SSH, vmrun ou VM iniciado. Builder acessível via SSH root com chave (`builder-access`, gitignored); não impresso.
- **Artefatos ausentes/conflitos:** sem ISO Full; sem build Zen 3 (rootfs genérico `-O2 -pipe`); sem tags/releases Git; lista Core inconsistente (Stage 4/check-stage4.py/packages: 9 apps, sem Kate; QA doc: 10 apps incl. Kate) — para A03; ISO Core anterior com 818 registros ainda não reconstruída (rebuild pendente); `executor_events.rs` não rastreado apesar de referenciado pela doc; `artifacts/iso/stage4.manifest` ≠ `manifests/fase-13-stage4.txt`.
- **Checksums (complemento, não bloqueia A02):** `artifacts/iso/SHA256SUMS` verificado em 2026-12-05 — stage4, ISO Core e Recovery retornam OK. Conflito registrado acima permanece: `manifests/fase-13-media-sha256.txt` diverge desses valores.
- **Installer avançou após a documentação:** sim. Working tree marca 02.1 (`executor_events.rs`, 5 testes) e 02.2 (ação `write` + política + `dbus_tests.rs`) concluídas; próxima tarefa documentada 02.4. Tudo não commitado; a doc referencia o arquivo não rastreado.

### A02 — evidência de procedência (2026-12-05, somente leitura)

**Snapshot Gentoo (fixado):** `manifests/gentoo-repository.lock` — snapshot `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c` (2026-12-02), commit timestamp 2026-12-02T23:52:20Z, origem `metadata/timestamp.commit_no_snapshot_assinado`. Confirmado em `docs/fase-03-base-build-consolidado.txt`. Perfis: `default/linux/amd64/23.0/systemd`, genérico `-O2 -pipe`, `CPU_FLAGS_X86` subconjunto da VM (znver3 NÃO aplicado), VIDEO_CARDS `vmware lavapipe` (Core) / `nvidia vmware lavapipe` (Builder).

**Stage 4 / ISO Core / Recovery (artefatos, gitignored) — verificados OK em 2026-12-05:**
- `artifacts/iso/SHA256SUMS` (stage4 `cb9f92b5…`, ISO Core `c1c970a0…`, Recovery `af1acc6a…`) confere com os arquivos — OK. `artifacts/iso/stage4.sha256` (`cb9f92b5…`) também confere.
- `artifacts/iso/stage4.manifest` (`project=30ee478…`, `gentoo=c85da85a…`, `compiler=16.2.1`) — self-consistent com os artefatos.
- `artifacts/iso/installed-packages.txt`: 833 registros (inclui konsole, dolphin, kate, ark, gwenview, plasma-pa, thumbnailers, kcolorpicker, gpgmepp, threadweaver).
- `artifacts/iso/stage4.manifest` (`project=30ee47858ed7b93f613b166564bf3cb033494a8a`) ≠ `manifests/fase-13-stage4.txt` (`project=3c206283852facbd344a5c4439c873313051ec3a`, commit 30ee478 cujo pai é 3c20628). Nenhum dos dois = HEAD atual (35ba4d0).
- `manifests/fase-13-media-sha256.txt` (commitado em 30ee478, 12:28) diverge: stage4 `9167267a…`, ISO Core `e564611e…`, Recovery `be2a7fcd…` — diverge dos artefatos. `manifests/fase-13-stage4-packages.txt` (818 registros) ≠ `installed-packages.txt` (833 registros).
- Conflito de código vs artefato: artefato (reconstruído 17:50–17:52 com 10 apps incl. Kate) vs código atual (9 apps, sem Kate, 3887ac9 às 21:39). Docs (`fase-13-stage4-iso-core.md`, `fase-13-qa-vmware-setup.md`) dizem "rebuild pendente" e "9 apps"/"10 apps" inconsistentes — ambos obsoletos em relação aos artefatos.

**Kernels K0/K1/K2 (`artifacts/kernels/*.tar.zst`, 09:15–10:01):** `manifests/fase-04-kernels-sha256.txt` confere (k0 `3d0f42a8…`, k1 `00288fd6…`, k2 `15a40594…`) — OK. Commitado em 4fb1ba4 (10:04). K0 = gentoo-dist-bin 6.18.65, K1 = prata-k1, K2 = prata-k2 (docs/fase-04-kernels.md).

**NVIDIA K2 (`artifacts/nvidia-k2/nvidia-k2-595.112.07.tar`, 10:17):** `manifests/fase-05-nvidia-k2-sha256.txt` confere (`361aea2d…`) — OK. Commitado em b80d5b1 (10:18). 595.112.07-r2, estável no snapshot, kernelopen, RTX 5060 Ti `10de:2d04`.

**Binpkgs Fase 03 (`artifacts/binpkgs-fase03/binpkgs/`, 488 .gpkg.tar, cópia host 10:41):** manifestos commitados em e0ff628 (08:38) — amostras conferidas OK: toolchain 5/5 (rust 1.99.1, llvm 23.1.6, binutils 2.47, gcc 16.2.1, glibc 2.43-r4), graficos 5/5 (llvm 22.1.8, mesa 26.2.7, vulkan-loader 1.4.363.0, xwayland 24.1.15), KDE 8/8 (kdesu-gui 6.7.6, kservice 6.31.0, kdbusaddons 6.31.0, sonnet 6.31.0, libdisplay-info 0.3.0, libXxf86vm 1.1.7, qtsvg 6.11.3, six 1.17.0), navegador 1/1 (firefox-bin 161.0.1), flatpak 2/2 (flatpak 1.18.4, acct-group/flatpak 0-r2). `manifests/fase-03-base-build-consolidado.txt` descreve 488 binpkgs (toolchain 5 + base + graficos + multimídia + Plasma 451 + navegador 20 + flatpak 19 + artcraft 11 arquivos). Etapa 6 ArtCraft (`manifests/fase-03-etapa6-artcraft-sha256.txt`, 11 arquivos de `usr/bin/craftlauncher*` + desktop + ícone + licenças) referencia arquivos da Builder — NÃO verificáveis neste checkout (gap). Etapa 6 etapa6 navegador/flatpak manifestos são verificáveis e OK em amostras.

**Origem Git / dirty tree:** HEAD 35ba4d0 (2026-12-05); working tree sujo (28 arquivos, a maioria CRLF→LF; conteúdo real = installer v0.2 + AGENTS.md + docs). Artefatos gitignored (não há histórico Git deles). `artifacts/iso/` foi reconstruída em 17:50–17:52 (após 5a8b308 17:49:41, antes de 3887ac9 21:39). Nenhum artefato foi reconstruído por este checkpoint.

**Gaps registrados (sem reconstruir por padrão):**
- Manifestos commitados (media-sha256, stage4.txt, stage4-packages) regenerados em A04 (5 dez 2026) para os artefatos publicados (ver A04 abaixo).
- `stage4.manifest` project hash (30ee478) ≠ HEAD e ≠ commit que gerou o artefato (5a8b308) — provenance ambígua; não corrigir manualmente.
- Artfato contém Kate (10 apps); código atual tem 9 apps (sem Kate) — decisão de produto pendente (A03).
- Etapa 6 ArtCraft não verificável neste checkout (arquivos da Builder).
- Sem ISO Full, sem build Zen 3, sem tags Git.

### A03 — evidência de consistência (2026-12-05, somente leitura)

**Decisão de produto (operador, 2026-12-05):** manter os 9 aplicativos atuais da Core, sem Kate. Lista canônica: konsole, dolphin, ark, spectacle, gwenview, plasma-nm, plasma-pa, kscreen, kinfocenter.

**Código/testes — consistentes (9 apps, sem Kate):**
- `packages/fase-03-grupos.txt` (grupo `desktop`): `kde-plasma/plasma-meta kde-apps/konsole kde-apps/dolphin kde-apps/ark kde-plasma/spectacle kde-apps/gwenview kde-plasma/plasma-nm kde-plasma/plasma-pa kde-plasma/kscreen kde-plasma/kinfocenter` — 9 apps.
- `build/build-packages.sh` (linha 13): mesmo grupo — 9 apps.
- `tests/media/check-stage4.py` (`REQUIRED_APPS`): 9 apps (konsole, dolphin, ark, spectacle, gwenview, plasma-nm, plasma-pa, kscreen, kinfocenter) — nenhum Kate. Verifica executáveis (quando existem), registros de Portage e `.desktop` (quando existem) antes do empacotamento.
- `docs/fase-13-stage4-iso-core.md` ("Conjunto Core (9 aplicativos)") — consistente.

**Docs QA obsoleta (não reescrita):** `docs/fase-13-qa-vmware-setup.md` linha 308 diz "10 aplicativos Core (Konsole, Dolphin, Kate, Ark, Spectacle, Gwenview, plasma-nm, plasma-pa, kscreen, kinfocenter)" e "grupo `desktop` agora declara os 10 aplicativos Core" — stale (não atualizada em 3887ac9). Registrada; A04 não reescreve docs (apenas manifestos).

**BL-001 (corrigido, commit 97ea0ec, 21:59):** `config/kde/prata-remove-unavailable-discover.js` — remove somente o atalho `org.kde.discover.desktop` dos painéis quando o Discover está ausente (inclusive no primeiro login). Instalado por `build/build-stage4.sh` (linha 54-55) em `usr/share/plasma/shells/org.kde.plasma.desktop/contents/updates/prata-remove-unavailable-discover.js`; verificado por `check-stage4.py` (arquivo obrigatório). Backlog (`docs/backlog-instalacao.md`) registra status `corrigido` no commit 97ea0ec.

**Flatpak (corrigido, commit e configuração versionados):** `config/portage/package.use/flatpak` = `sys-apps/flatpak X` (integra autenticação XWayland com o sandbox). `build/build-stage4.sh` linhas 47-48, 66, 88 installam o arquivo e fixam `=sys-apps/flatpak-1.18.4`. Log/manifesto: `manifests/fase-03-etapa6-flatpak-sha256.txt` (19 pacotes, OK em amostras).

**uinput (corrigido, configuração versionada):** `config/systemd/modules-load.d/steam-input.conf` = `uinput` (carrega no boot; logind concede acesso só à sessão local ativa). Instalado por `build/build-stage4.sh` linhas 52-53 em `/etc/modules-load.d/steam-input.conf`. `config/portage/package.accept_keywords/gaming-devices` = `=games-util/game-device-udev-rules-20260625 ~amd64`; `config/portage/package.use/gaming-devices` = `games-util/game-device-udev-rules acl systemd -elogind`.

**Manifestos — regenerados em A04 (5 dez 2026):** `manifests/fase-13-media-sha256.txt` (cb9f92b5…, c1c970a0…, af1acc6a…), `manifests/fase-13-stage4.txt` (project=30ee478), `manifests/fase-13-stage4-packages.txt` (833 registros) — todos agora batem com `artifacts/iso/`. `artifacts/iso/` contém Kate (10 apps) construída em 17:50–17:52, antes de 3887ac9 (21:39) remover Kate do código. Nova revisão (9 apps, sem Kate) em `releases.new.20261205/` na Builder.

**Não feito (por escopo):** nenhum commit, nenhuma alteração de artefatos publicados, nenhum toque na frente Installer. Build executado em A04 (ver A04 abaixo).

### A04 — evidência de rebuild (2026-12-05, Builder 192.168.190.129)

**Pré-requisitos verificados e executados na Builder (SSH via ssh.exe Windows):**
- Builder ligada (192.168.190.129, hostname `gentoo-builder`, uptime 6 min). SSH root OK via `/mnt/c/Windows/System32/OpenSSH/ssh.exe -i artifacts/vms/gentoo-builder/builder-access`.
- Rootfs `/var/lib/gentoo-performance/rootfs/zen3` com `usr/lib/systemd/systemd` + `usr/bin/startplasma-wayland`; snapshot lock `c85da85a…` == `var/db/repos/gentoo/metadata/timestamp.commit`; nenhum pseudofilesystem montado; 255 GB livres.
- Ferramentas presentes: rsync, zstd, python3, chroot, systemctl, gcc, catalyst, grub-mkrescue, xorriso, mksquashfs, dracut, dmsetup, gpg.

**Mudança necessária (A03):** Kate removida do rootfs — `emerge --unmerge` de `kde-apps/kate-26.08.3`, `kate-addons`, `kate-common`, `kate-lib` e `kde-frameworks/threadweaver-6.31.0` (threadweaver sem dependentes; ktexteditor/ktextwidgets/syntax-highlighting mantidos por plasma-workspace/dolphin/konsole). 9 apps Core permanecem.

**Build da nova revisão (project-new, work dir separado `releases.new.20261205/`):**
- `build-stage4.sh 35ba4d01c9d9afba858bfc5efacfe966796f485f` → OK. check-stage4.py: "Aplicativos Core (9) presentes: executáveis, registros de Portage e .desktop."
  - `gentoo-prata-core-stage4.tar.zst`: `cf14133ffc3ae72c1ea14596c65fedf84b485ed023ece2131b36026da0f9e742` (3 164 669 380 bytes)
  - `installed-packages.txt`: 828 registros (sem Kate; 833 → 828)
  - `stage4.manifest`: project=35ba4d01c9d9afba858bfc5efacfe966796f485f, gentoo=c85da85a…, compiler=16.2.1
  - `stage4.sha256`: cf14133f…
- `build-media.sh` → OK. El Torito UEFI Core + Recovery confirmados; `sha256sum --strict -c SHA256SUMS` → SUCESSO para os 3 artefatos.
  - `gentoo-performance-core-amd64.iso`: `1c3aadb403e352a7db08887b803bf5c03c5622b388ef189f94e8c69b367346af` (4 833 705 984 bytes)
  - `gentoo-performance-recovery-amd64.iso`: `5cf0e95e49b56a156d5d61699507351e30f7508476189296ef222cad7e311aa2` (620 945 408 bytes)

**Auditoria de higienização (check-stage4.py, executada pelo build):** Stage 4 sem identidade de máquina, credenciais locais ou chaves de host; etc/machine-id e etc/fstab vazios; etc/shadow sem hashes; nenhum ssh_host_*, portage/gnupg/, NetworkManager/system-connections/, root/, home/.

**Testes de presença de apps (check-stage4.py):** 9 apps presentes: konsole, dolphin, ark, spectacle, gwenview, plasma-nm, plasma-pa, kscreen, kinfocenter. Kate ausente (usr/bin/kate, .desktop, Portage record — nenhum encontrado no tarball).

**Artefatos publicados (artifacts/iso/) preservados integralmente:** stage4 tarball (cb9f92b5…), ISO Core (c1c970a0…), ISO Recovery (af1acc6a…), installed-packages.txt (833 registros), stage4.manifest (project=30ee478), SHA256SUMS. Restaurar releases/ do Builder para o estado publicado (stage4.tar.zst restaurado do backup; installed-packages.txt e stage4.manifest copiados do repositório).

**Manifestos regenerados para os artefatos publicados (manifests/fase-13-*.txt):**
- `manifests/fase-13-media-sha256.txt`: cb9f92b5…, c1c970a0…, af1acc6a… (matches artifacts/iso/SHA256SUMS)
- `manifests/fase-13-stage4.txt`: cópia de artifacts/iso/stage4.manifest (project=30ee478)
- `manifests/fase-13-stage4-packages.txt`: cópia de artifacts/iso/installed-packages.txt (833 registros)

**Não feito:** nenhum commit, nenhuma alteração de artefatos publicados, nenhum toque na frente Installer, nenhuma reconstrução de binpkgs. Nova revisão em `releases.new.20261205/` na Builder (não copiada ao repositório).

### A05 — evidência de homologação (2026-12-05, nova revisão A04)

**Validações históricas registradas (operador, 04/12/2026, revisão anterior — 10 apps, com Kate):**
- Instalação em VMware (`gentoo-iso-virtual-qa`): payload verificado (SHA-256), plano mostrado, senhas aceitas, ESP e Btrfs criados, Stage 4 extraído, systemd-boot instalado, entrada `prata-k1.conf` publicada na ESP. Sistema `f6c48c04-3cf1-4c8a-b4f6-a8f6c7a531d3`.
- Boot independente da ISO: validado com K1 e entrada `prata-k1.conf`.
- KDE Plasma 6.7.6 / Wayland: desktop e painel carregados.
- Login com conta local: bem-sucedido.
- Aplicativos desktop: Konsole e Dolphin ausentes da Stage 4 da revisão anterior (pendência de QA confirmada em 04/12/2026); correção aplicada em 3887ac9 (grupo `desktop` declara 10 apps) e 97ea0ec (BL-001); nova revisão (A04) verifica presença dos 9 apps.
- Conectividade com internet: restabelecida após correção dos serviços VMware (VMnetDHCP e VMware NAT Service); confirmar DHCP/DNS/HTTPS após reboot — pendente.
- Criação de usuário: conta local criada na instalação (04/12/2026).

**Testes de regressão essenciais da nova revisão (A04, 5 dez 2026):**
- Stage 4 checksum: `cf14133ffc3ae72c1ea14596c65fedf84b485ed023ece2131b36026da0f9e742` — OK (artifacts/iso/new.20261205/gentoo-prata-core-stage4.tar.zst).
- `zstd -t`: OK (10 952 683 520 bytes decompressos).
- `check-stage4.py`: "Stage 4 sem identidade de máquina, credenciais locais ou chaves de host. Aplicativos Core (9) presentes: executáveis, registros de Portage e .desktop."
- `tar -tf`: Kate ausente (usr/bin/kate, .desktop, Portage record — nenhum encontrado).
- `stage4.manifest`: project=35ba4d01c9d9afba858bfc5efacfe966796f485f, gentoo=c85da85a…, compiler=16.2.1.
- `installed-packages.txt`: 828 registros (sem Kate; 833 → 828). 9 apps presentes: konsole, dolphin, ark, spectacle, gwenview, plasma-nm, plasma-pa, kscreen, kinfocenter.

**Procedência do build (nova revisão A04):**
- Commit: `35ba4d01c9d9afba858bfc5efacfe966796f485f` (HEAD, 2026-12-05).
- Alterações não commitadas que influenciaram os artefatos: Kate removida do rootfs (`/var/lib/gentoo-performance/rootfs/zen3`) — não está no git; BL-001 fix (97ea0ec, commitado), flatpak fix (commitado), uinput fix (commitado); working tree sujo (28 arquivos modificados, a maioria CRLF→LF; 4 novos não rastreados).
- Snapshot Gentoo: `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c` (2026-12-02) — conferido contra `var/db/repos/gentoo/metadata/timestamp.commit` na Builder.
- Não tratar a regeneração dos manifestos antigos (fase-13-*) como comprovação de procedência — os manifestos regenerados descrevem os artefatos publicados (project=30ee478), não a nova revisão.

**Critérios ainda não validados — transferidos para Fase C (não executados, não aprovados):**
- UEFI boot da nova ISO Core — ISO Core completa (4,83 GB) e Recovery ISO (620 MB) recuperadas da Builder e validadas contra manifestos A04 (sha256sum --strict --check OK; stage4.sha256 OK); boot em VM transferido para 03.5/03.3/03.4 (Fase C).
- Recusa de payload adulterado sem escrita — não testado na nova revisão.
- Instalação offline — não repetida (validação histórica registrada para a revisão anterior).
- Boot sem ISO — não repetida (validação histórica registrada).
- Login — não repetido (validação histórica registrada).
- Apps/associações — não repetido (validação histórica registrada; nova revisão tem 9 apps verificados por check-stage4.py).
- BL-001 — não repetido em VM (config verificado em build-stage4.sh; arquivo instalado).
- DHCP/DNS/HTTPS após reboot — não repetido (validação histórica registrada).
- Áudio — não repetido (validação histórica registrada).

**Não feito:** nenhum commit, nenhuma alteração de artefatos publicados, nenhum toque na frente Installer, nenhuma reconstrução de binpkgs, nenhum checksum regenerado, nenhum teste de homologação em VM executado (transferido para Fase C). Nova revisão em `releases.new.20261205/` na Builder; artefatos completos em `artifacts/iso/new.20261205/` (Core ISO 4,83 GB, Recovery ISO 620 MB, stage4 3,16 GB, SHA256SUMS original A04) — validados contra os manifestos originais. Cópia parcial (2,1 GB) preservada como `gentoo-performance-core-amd64.iso.partial.bak`.

**Milestone A — operacionalmente concluída (2026-12-05).** A01–A06 concluídos operacionalmente. Pendências transferidas (não aprovadas, não declaradas aprovadas): UEFI boot da nova ISO Core, recusa de payload adulterado, instalação offline, boot sem ISO, login, apps/BL-001, DHCP/DNS/HTTPS, áudio → Fase C (03.5 revalidar Core publicada imutável; 03.3/03.4 homologação v0.3 em VM); regressão completa de build-packages.sh (flock) → C02 (locks validados em C02; regressão de build completa pendente).


### 02.4-I — evidência de construção da ISO QA (06/12/2026)

Fonte: saída do terminal fornecida pelo operador. O script terminou sem erro reportado. Os insumos conferidos foram:

| Insumo | SHA-256 |
|---|---|
| Core original Stage 4 | `cb9f92b57ac195bd577540fda28be65bda9008ae3fe9bfb105161ad166054790` |
| K0 | `3d0f42a81259c4160b785f59cb181b5f6cf5363a996f139397923bea4fc3327b` |
| K1 | `00288fd63f187789d2fe856d0fe2dc72bad91e8344e338b51caf3fd1ff1ee817` |
| NVIDIA K2 | `361aea2d9b964fd34771fdaeec7af377fec8b688a87780e3943a85949673efb1` |
| Engine QA gzip | `1cbf3fa5775c0d1cc2f40321119b4d2efcc932db7a58b9be79051b0b5f2a6e36` |
| Pacote de confiança QA | `2278aab7d4bc4cff71bc7cf2e7de6fcc7d4c6197fe59d508469d4af18613399e` |

O log registrou a assinatura QA válida, verificação do payload copiado, criação dos links de serviço do serial-getty e Engine QA, hashes do kernel/initramfs/config/manifest, `dmsquash-live`, conclusão do SquashFS, ISO de 3 786 320 setores e entrada UEFI El Torito. SHA-256 final em §4.2. Nenhuma compilação adicional de pacotes foi necessária segundo o fluxo de build preparado.

**Limites:** a saída não demonstra o boot, a disponibilidade efetiva de SDDM/Plasma/Polkit/Engine no convidado, nem a ausência de escritas durante os três cenários; também não comprova uma segunda leitura do hash no caminho publicado ou a transferência para o host. Não houve nova inspeção do checkout, `git status` ou dos artefatos de produção nesta atualização documental.

**Próximo à época deste registro:** 02.4-J (posteriormente executado). Não executar 02.5, não aceitar confiança QA como oficial e não autorizar escrita real apenas com a evidência deste build.


### 02.4-J–N.7 — registro histórico de 06/12/2026

ISO QA v2 construída, transferida e homologada nos três cenários reais, sem substituição manual de binários; contadores agregados de escrita e descarte zerados nos dois discos no ensaio completo. Core/Full futuras ainda não reconstruídas com a correção. 02.4-N.1–N.5 validadas; N.6 atualizada documentalmente, aguardando revisão final do operador; N.7 encerrada operacionalmente com ressalvas por autorização explícita. 02.5 em execução, com launcher de teste e sem escrita real; 02.3 permanece bloqueada. Ver `docs/qa-polkit-02.4.md` para evidências, hashes e limites.

O pacote histórico da regressão inicial com overlay temporário não está disponível no checkout e não foi recuperado. O journal/trace e os contadores individuais da segunda execução v2 não foram preservados. As capturas v2 e os contadores agregados foram conferidos. O operador autorizou o encerramento com base nas evidências combinadas disponíveis, sem declarar coletadas as evidências ausentes. Não promover Core/Full nem declarar testes adicionais realizados.

## Decisão de encerramento — 06/12/2026 (histórico)

- **02.4-N:** ENCERRADA FORMALMENTE, com validação confirmada pelo responsável do projeto.
- **02.5-G:** LIBERADA PARA IMPLEMENTAÇÃO.
- **02.3:** permanece bloqueada, conforme dependências originais.
- **Próximo trabalho:** parser binário PRCR v1, validação de selos e testes unitários.

A implementação 02.5-G deve utilizar exclusivamente credenciais fictícias e executor substituto durante sua homologação. Nenhuma gravação real está autorizada por este registro.

## 02.5-G — encerramento do escopo QA e transição para 02.6

**Estado atual:** 02.4-N permanece encerrada. 02.5-G encerrada no escopo de
transporte e executor substituto em barramento privado. Próxima frente de
implementação: 02.6. O aceite integral da rota de produção de 02.5 e a
homologação real não são declarados por este registro.

- Regressão anterior: 54 testes unitários e 3 D-Bus aprovados, sem falhas.
- Regressão de fechamento: 54 unitários e 4 D-Bus aprovados (58 no total);
  `cargo check --locked` e `git diff --check` aprovados. Avisos de código
  ainda não conectado à produção são esperados nesta configuração.
- Contrato QA: `PrepareInstall(stss) -> (ssstutass)` e
  `StartInstall(ssbh) -> s`. Hostname e usuário integram o plano; as duas
  senhas permanecem em PRCR v1. Retorno de StartInstall é aceitação, não sucesso.
- Introspecção real do serviço de teste confere com o XML QA; modo session
  recusa ambos os métodos Write sem alcançar Polkit nem executor.
- XML de produção, política D-Bus/Polkit, scripts Bash e UI permanecem intactos.
  A rota real não é acessível: não foi realizada instalação ou formatação.
- Isolamento de descritores, concorrência, revalidação, stderr limitado e
  resultados terminais foram exercitados com fixtures. Isso não substitui
  contadores de escrita de um disco real, o teste Gentoo isolado ou a auditoria
  de confiança oficial 02.3. O teste Gentoo continua ignorado neste WSL2.
- Evidências locais: `artifacts/qa/02.5-G/regressao-20261206T183528241522Z.log` e `artifacts/qa/02.5-G/sha256-20261206T183528241522Z.txt`.

02.6 deve expor fases e um único resultado terminal, por operação e remetente,
sem confundir aceitação com sucesso. Definir consulta de estado para cobrir
corrida entre resposta e eventos, isolamento entre clientes e perda de serviço.
Não introduzir cancelamento destrutivo nesta etapa; a homologação de interrupção
permanece na 02.10. A integração produtiva precisa ser concluída antes de 02.8;
03.1–03.6 e D01–D04 permanecem gates da Full física. Os critérios normativos
originais continuam válidos; este registro atualiza apenas o estado operacional.

## 02.6 — encerramento QA e transição para 02.7

**Estado:** 02.6 validada e encerrada no escopo normativo de barramento privado
com executor substituto. Próxima tarefa: 02.7, ligação da revisão e do progresso
à interface Qt. 02.4-N e 02.5-G QA permanecem encerradas.

- Regressão 02.6-C reportada pelo operador: 59 testes unitários e 4 testes
  D-Bus aprovados (63 no total), zero falhas. Os quatro testes D-Bus foram
  executados separadamente; o teste Gentoo isolado continua reservado.
- `StartInstall` devolve aceitação, não sucesso. `GetOperation(s) -> (sass)`
  fornece estado, fases ordenadas e código de erro, restritos ao remetente.
- `OperationPhase(ss)` e `OperationFinished(sss)` são sinais dirigidos;
  estado consultável é a fonte de verdade. Sete fases, terminal único,
  histórico limitado a 64 operações e rejeição de acesso por outro cliente.
- Regressão inclui perda de notificações, desconexão do cliente após aceitação,
  recusa de acesso por nova conexão, perda do serviço, `cleanup_failed` e
  `outcome_unconfirmed`. Não há repetição automática nem falso sucesso.
- Em 02.7, a interface deve representar a perda de serviço/ausência de resposta
  como estado indeterminado, preservar a composição aprovada e testar
  confirmação, bloqueio de duplicação, progresso, sucesso, recusa,
  cancelamento de autenticação, falha e teclado em 640 × 360.
- Contratos QA e produção permanecem separados. Não houve execução real,
  formatação ou homologação física. Os avisos de código ainda não ligado à
  produção não são considerados resolvidos. A ligação produtiva de 02.5–02.7
  e a confiança oficial de 02.3 permanecem requisitos de 02.8.
- Evidências de fechamento: `artifacts/qa/02.6/fechamento-20261206T190238174948Z.log` e `artifacts/qa/02.6/sha256-20261206T190238174948Z.txt`. O registro distingue o
  resultado de testes reportado pelo operador da checagem executada agora;
  os hashes identificam o checkout no fechamento, não autenticam o log anterior.

## 02.3–02.8 — fechamento de 07/12/2026

Ver [relatório de homologação Core](docs/homologacao-core-02.8.md) para evidências, revisões da ISO, incidentes e resultados de testes. 02.8 encerrada; 02.9 e 02.10 permanecem pendentes. Os registros anteriores são históricos, não checkpoints ativos. Nenhum teste novo foi executado nesta consolidação documental.
