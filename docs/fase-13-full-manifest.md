# Manifesto de edições Core/Full — C01 (2026-12-05)

**Última atualização: 06/12/2026.** C01 e C02 operacionais: composição aprovada e candidata de engenharia Full construída e verificada estaticamente em 05/12/2026. C02.1 parcial (configurações preparadas, sem resolução final de dependências ou novo build). A Full definitiva com Installer v0.3 ainda não foi construída nem homologada. Artefatos C02 em `artifacts/iso/new.20261205-full/`.

Fonte de prioridades e estados: `ROADMAP.md`; contratos e critérios normativos do Installer: `docs/prata-installer-v0.2.md`. As evidências de 05/12 abaixo descrevem a revisão efetivamente construída, não a composição final futura. Esta atualização é documental: não houve nova inspeção do checkout, compilação ou homologação da Full.

## Decisão de composição — 07/12/2026

Por decisão do operador, Gamescope fica excluído da Full v1.0, não apenas desativado por padrão. Não distribuir o pacote nativo, binários, sessões, wrappers ou extensões Gamescope do Steam Flatpak. KWin Wayland, Steam/Proton, GameMode, MangoHud, SDL2 e mpv permanecem. A política não impede instalações voluntárias externas pelo administrador; não oferecer Gamescope pelo PrataOS. A revisão C02 e seus 853 registros são evidência histórica, não o manifesto da futura Full. Não alterar releases existentes nem remover dependências compartilhadas indiscriminadamente. Novo Stage4/ISO e homologação ainda pendentes; se uma extensão Flatpak for encontrada no payload, bloquear a publicação e removê-la especificamente antes de repetir o build.

## Prioridades (ordem de decisão do operador)

1. Jogos
2. Inteligência artificial local
3. Navegação
4. Produção multimídia

## Core (base da Full — distinguir revisões)

| Revisão / artefato | Registros de Portage | Local / estado |
|---|---:|---|
| Core publicada original (04/12) | 833 | `artifacts/iso/` — imutável, com Kate; evidências históricas de instalação e boot K1, regressão 03.5 pendente |
| Nova Core A04/A05 (05/12) | 828 | `artifacts/iso/new.20261205/` — candidata sem Kate; integridade e auditoria estática verificadas; homologação em VM pendente (C03) |
| Full C02 (05/12) | 853 | `artifacts/iso/new.20261205-full/` — candidata de engenharia, derivada da base de 828 registros; não homologada |

A nova Core tem Stage 4 3,16 GB compactado / **10,95 GB de fluxo tar descompactado**, 487 476 arquivos (entradas no tar), ISO Core **4,83 GB** (medido). Lista canônica: 9 apps Core (konsole, dolphin, ark, spectacle, gwenview, plasma-nm, plasma-pa, kscreen, kinfocenter), sem Kate. Os requisitos abaixo referem-se a essa composição, não à revisão original.

| Artefato | SHA-256 documentado |
|---|---|
| Stage 4 Core original | `cb9f92b57ac195bd577540fda28be65bda9008ae3fe9bfb105161ad166054790` |
| ISO Core original | `c1c970a0f30e6a1341e9a067607795b07255cbfb71b9122b81f48ef95741781c` |
| Stage 4 Core A04 | `cf14133ffc3ae72c1ea14596c65fedf84b485ed023ece2131b36026da0f9e742` |
| ISO Core A04 | `1c3aadb403e352a7db08887b803bf5c03c5622b388ef189f94e8c69b367346af` |
| ISO Recovery A04 | `5cf0e95e49b56a156d5d61699507351e30f7508476189296ef222cad7e311aa2` |

Hashes da Full C02 e da Recovery publicada original: consultar os respectivos `SHA256SUMS` preservados e conferir contra os artefatos. Não substituir manifestos nem promover candidatas para resolver divergências de procedência.

### Componentes Core (obrigatórios, já presentes)

| Grupo | Pacotes / artefatos |
|---|---|
| Base | systemd, coreutils, bash, NetworkManager, polkit, nftables, btrfs-progs, openssh, ca-certificates |
| Toolchain (rebuilds) | binutils, GCC 16.2.1, glibc 2.43, LLVM 23.1.6, Rust 1.99.1, cmake, ninja, meson, go, gdb, boost, python 3.14 |
| Gráficos | Mesa 26.2.7, DRM, Wayland, Vulkan loader, XWayland, libglvnd |
| Multimídia | PipeWire 1.6.9, WirePlumber, FFmpeg |
| Desktop | KDE Plasma 6.7.6 (plasma-meta), SDDM 0.21.0, 9 apps Core |
| Jogos | flatpak 1.18.4 + Steam Flatpak (com.valvesoftware.Steam 1.0.0.87, Freedesktop Platform 26.08, i386 compat), game-device-udev-rules, steam-input.conf |
| Navegação | firefox-bin 161.0.1 (Wayland; -browser-integration desabilitado) |
| Produtividade | ArtCraft Launcher (craftlauncher 0.3.0+build.19.1, Apache-2.0) |
| Kernels | K0 6.18.65 (live/recuperação), K1 6.18.65-gentoo-prata-k1, K2 6.18.65-gentoo-prata-k2, NVIDIA K2 595.112.07 |

### Requisitos do live (Core)

- K0 kernel + initramfs (dracut, dmsquash-live, bash, btrfs, isofs/squashfs/loop/overlay/sr_mod/ahci/mptspi/vmw_pvscsi/usb-storage/uas/xhci_pci)
- SquashFS do live root, systemd-bootx64.efi, grub.cfg UEFI
- Ferramentas live: sgdisk, mkfs.fat, mkfs.btrfs, btrfs, rsync, zstd, cryptsetup, efibootmgr
- Instalador: install-core.sh, storage-layout.sh, storage-recovery.sh, install-kernel.sh + core-payload.sh
- Identidade da Builder não incluída (machine-id vazio, hostname `prata-live`, resolv.conf stub)

### Requisitos do payload instalado (Core)

- Stage 4 (rootfs Core): sem homes, caches de compilação, chaves SSH de host, chaveiro Portage, senhas, machine-id, configurações de rede vinculadas à Builder
- fstab/UUIDs gerados na instalação; senhas de conta local e root definidas na instalação
- 9 apps Core, Plasma Wayland + XWayland, SDDM, NetworkManager, pipewire sockets, wireplumber; sshd desabilitado
- Steam Flatpak system-wide (i386 compat), firefox-bin Wayland, craftlauncher, steam-input.conf
- Manifesto: profile=core, project=35ba4d0, gentoo=c85da85a…, compiler=16.2.1

## Full (composição aprovada — candidata C02)

**Full = Core + jogos + reprodução multimídia.** IA local NÃO incluída por padrão (instalável posteriormente). Navegação herdada da Core (firefox-bin).

### Obrigatórios (Full)

| Grupo | Pacotes / artefatos | Justificativa |
|---|---|---|
| Jogos | Gamescope, GameMode, MangoHud, SDL, suporte a controles (gamepads/udev) | Prioridade 1. Proton gerenciado pelo próprio Steam (fase 06) — DXVK/VKD3D-Proton NÃO são duplicados (já fornecidos pelo Proton). Gamescope para sessões de jogos; GameMode para latência; MangoHud para FPS/frametime; SDL para multimídia; gamepads/udev para controles |
| Reprodução multimídia | mpv | Prioridade 4. FFmpeg já na Core; mpv para reprodução acelerada (hardware) |

### Excluídos (decisão do operador)

| Grupo | Motivo |
|---|---|
| Blender | Excluído — não é requisito da Full inicial |
| Lutris | Excluído — Steam cobre o fluxo principal |
| OBS Studio | Excluído — não é requisito da Full inicial |
| DXVK / VKD3D-Proton (duplicado) | Já fornecidos pelo Proton — não duplicar |
| IA local (CUDA, PyTorch, TensorRT, OptiX, modelos) | Não incluído sem necessidade comprovada; instalável posteriormente |
| ProtonUp-Qt | Instalável posteriormente |
| Dependências exclusivas de Blender/Lutris/OBS | Excluídas, preservando bibliotecas compartilhadas |

### Opcionais (instaláveis posteriormente — não default)

| Grupo | Pacotes / artefatos |
|---|---|
| IA local | CUDA, cuBLAS, cuDNN, TensorRT, PyTorch, llama.cpp |
| ProtonUp-Qt | Versões alternativas de Proton |

### Posteriormente (fora do escopo da Full inicial)

- IA local completa — exige GPU física validada + autorização
- PGO/LTO, sched_ext, perfis zen3 — adiados para Milestone E
- Apps próprios em Rust (Spotlight, System Monitor, System Control, Automation Engine, Local Intelligence) — Fase F
- Performance Engine em Rust — Fase E/F

### Requisitos do live (Full)

**Candidata de engenharia C02 (histórico):** live textual equivalente ao Core (K0, SquashFS, initramfs, ferramentas live e instalador CLI), sem novos pacotes gráficos no live; mudou o payload instalado. Estimativa histórica do live: ~1,2 GB de SquashFS + initramfs.

**Full definitiva v0.3 (pendente, 03.2/03.3):** live K0 com KDE Plasma/KWin/Wayland e Installer gráfico, Engine privilegiado, serviço/política D-Bus, ações Polkit separadas e referência oficial assinada da Full. Preservar ferramentas de armazenamento, recuperação e proteção da mídia de instalação. O live e o payload são componentes independentes: não copiar indiscriminadamente os pacotes do payload para o live. Medir novamente o tamanho da ISO após a integração. O requisito histórico de live inalterado não se aplica a esta etapa.

A ISO gráfica de QA da tarefa 02.4 é independente: usa a Core original e confiança exclusiva de QA; não é a Full v0.3 nem deve fornecer credenciais, chaves ou configurações de QA à release.

### Requisitos do payload instalado (Full)

- Mesmo Stage 4 Core + pacotes adicionais (jogos + reprodução multimídia)
- Requisito normativo 03.1 (pendente): Engine e executor verificam a referência oficial assinada, edição, manifesto e integridade do payload, além da capacidade do destino, antes de qualquer gravação. Rejeitar referência de outra edição, payload adulterado e destino insuficiente; preservar todas as revalidações de identidade e autorização da v0.2.
- Não reciclar identidade da Builder (machine-id, UUIDs, credenciais)
- Steam Flatpak, firefox-bin, ArtCraft preservados como na Core
- FFmpeg, PipeWire e aceleração de vídeo por hardware preservados
- Integração funcional de Gamescope, MangoHud e GameMode com Steam Flatpak é requisito a demonstrar; a auditoria C02 comprovou presença de componentes, não sua execução dentro do sandbox.
- Sem serviços permanentemente ativos sem necessidade

## Classificação resumida

| Componente | Core | Full (obrigatório) | Full (opcional) | Posteriormente |
|---|:---:|:---:|:---:|:---:|
| Base/toolchain/gráficos/Plasma | ✓ | ✓ (herdado) | | |
| Steam Flatpak + i386 compat | ✓ | ✓ (herdado) | | |
| firefox-bin | ✓ | ✓ (herdado) | | |
| ArtCraft | ✓ | ✓ (herdado) | | |
| FFmpeg / PipeWire / aceleração de vídeo por hardware | ✓ | ✓ (herdado) | | |
| Gamescope / GameMode / MangoHud / SDL / gamepads | | ✓ | | |
| mpv | | ✓ | | |
| Blender / Lutris / OBS Studio | | | ✗ (excluídos) | |
| DXVK / VKD3D-Proton | | | ✗ (já fornecidos pelo Proton) | |
| ProtonUp-Qt / IA local | | | ✓ | |
| PGO/LTO, sched_ext, zen3 | | | | ✓ |
| Apps próprios em Rust | | | | ✓ |

## Tamanhos medidos e estimativas (candidatas de 05/12)

### Nova Core A04/A05 (medido, não estimado)

| Métrica | Valor | Fonte |
|---|---|---|
| Stage 4 compactado | 3,16 GB | `artifacts/iso/new.20261205/gentoo-prata-core-stage4.tar.zst` |
| Stage 4 descompactado (fluxo tar; não equivale ao espaço efetivamente ocupado no Btrfs) | 10,95 GB | `zstd -t` (10 952 683 520 bytes) |
| ISO Core | 4,83 GB | `artifacts/iso/new.20261205/gentoo-performance-core-amd64.iso` |
| Arquivos no Stage 4 | 487 476 | `tar -tf` |
| Registros de Portage | 828 | `installed-packages.txt` |

### Full (medido — C02, 2026-12-05)

| Métrica | Valor medido | Fonte |
|---|---|---|
| Stage 4 compactado | 3,18 GB (3 177 653 394 B) | `artifacts/iso/new.20261205-full/gentoo-prata-full-stage4.tar.zst` |
| Stage 4 descompactado (fluxo tar; não equivale ao espaço efetivamente ocupado no Btrfs) | 10,99 GB (10 999 470 080 B) | `zstd -t` |
| ISO Full | 4,85 GB (4 846 696 448 B) | `artifacts/iso/new.20261205-full/gentoo-performance-full-amd64.iso` |
| ISO Recovery | 0,62 GB (620 949 504 B) | `artifacts/iso/new.20261205-full/gentoo-performance-recovery-amd64.iso` |
| Arquivos no Stage 4 | 489 675 | `tar -tf` |
| Registros de Portage | 853 (Core 828 + 25) | `installed-packages.txt` |
| Espaço mínimo de instalação | ~25 GB | Sistema 11,0 GB + ESP 2 GiB + kernels ~0,5 GB + @games/@cache ~5–10 GB + @snapshots ~5 GB (Btrfs, sem compressão fixa) |
| Espaço recomendado | ~40 GB | 25 GB mínimo + margem para jogos, caches e snapshots da Full |


### Com IA local (opcional, posterior — não incluso)

| Métrica | Estimativa |
|---|---|
| Sistema instalado | ~20–25 GB (+6–10 GB de CUDA/cuBLAS/cuDNN/TensorRT/PyTorch/llama.cpp) |
| ISO Full com IA | ~12–15 GB |
| Espaço mínimo com IA | ~40 GB |

### Com ProtonUp-Qt (opcional, posterior — não incluso)

| Métrica | Estimativa |
|---|---|
| Sistema instalado | ~+0,1–0,3 GB |
| ISO Full com ProtonUp-Qt | ~+0,1–0,3 GB |

## Notas e restrições

- A nova Core de 828 registros é a base da Full C02: nenhum pacote Core foi removido ou recompilado nessa etapa histórica. C02.1 pode exigir recompilação seletiva de dependências com USE diferentes, apenas no ambiente Full isolado.
- IA local não é aprovada para instalação por padrão (decisão do operador em A03/C01); a Full default não a inclui.
- Novos apps só com autorização do operador (C01).
- Não reciclar identidade da Builder (machine-id, UUIDs, credenciais, chaves SSH).
- O live da candidata C02 não ganhou novos pacotes; a Full definitiva exige o live gráfico descrito acima.
- A Full não deve ser declarada funcional sem o gate completo da Fase C (03.1–03.6), incluindo a Fase B e a decisão de escopo C02.1. C03 é a homologação independente da nova Core.
- O limite de 8 GiB da Core não deve ser reutilizado automaticamente para a Full. O mínimo técnico da edição Full deve ser definido e validado em 03.1, considerando payload, ESP, kernels e overhead do armazenamento. Os ~25 GB mínimos e ~40 GB recomendados são estimativas, não limites comprovados pelo Engine.

## Aprovação necessária antes do C02

- [x] Aprovar a composição obrigatória da Full (Gamescope, GameMode, MangoHud, SDL + controles, mpv + dependências) — aprovado em C02 (2026-12-05)
- [x] Excluir Blender, Lutris, OBS Studio — aprovado em C02 (2026-12-05)
- [x] Evitar duplicação de DXVK/VKD3D-Proton (já fornecidos pelo Proton) — aprovado em C02 (2026-12-05)
- [x] ProtonUp-Qt e IA local instaláveis posteriormente — aprovado em C02 (2026-12-05)
- [x] Não incluir CUDA Toolkit, PyTorch, TensorRT, OptiX ou modelos de IA sem necessidade comprovada — aprovado em C02 (2026-12-05)
- [x] Não adicionar serviços permanentemente ativos sem necessidade — aprovado em C02 (2026-12-05)
- [x] Preservar separação live/payload — aprovado em C02 (2026-12-05)
- [x] Adiar Zen 3, PGO, LTO, sched_ext para Milestone E — aprovado em C02 (2026-12-05)
- [x] Aprovar o tamanho mínimo de instalação (~25 GB) e o ISO estimado (~5,5–6,5 GB) — valores reais após o C02: ISO Full 4,85 GB, sistema instalado 10,99 GB, mínimo ~25 GB, recomendado ~40 GB

## C02 — execução e procedência (2026-12-05)

### Procedência

| Item | Valor |
|---|---|
| Revisão Git (manifesto) | `35ba4d01c9d9afba858bfc5efacfe966796f485f` (HEAD do working tree; alterações de build/docs não commitadas — ver ROADMAP.md) |
| Snapshot Gentoo | `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c` (plasma 6.7.6) |
| Compilador | GCC 16.2.1 |
| Flags | `-O2 -pipe` (VM sem znver3 — ver AGENTS.md) |
| Perfil | `full` (profile=full no manifesto; Core preservada como base) |
| Builder | Gentoo Builder VM (hostname gentoo-builder) |
| Rootfs | `/var/lib/gentoo-performance/rootfs/full` (cópia do Core + 25 pacotes Full) |
| Overlay local | GURU overlay (local, 3 pacotes: mangohud, imgui, implot) — apenas na Full |

### Pacotes Full adicionados (25, Core → Full)

| Pacote | Versão | Justificativa |
|---|---|---|
| gui-wm/gamescope | 3.17.0 | Prioridade 1 — sessões de jogos |
| games-util/gamemode | 1.8.2 | Prioridade 1 — latência de CPU |
| games-util/mangohud | 0.8.4 | Prioridade 1 — FPS/frametime overlay |
| media-video/mpv | 0.41.0-r2 | Prioridade 4 — reprodução multimídia acelerada |
| media-libs/libsdl2 | 2.32.10 | Prioridade 1 — SDL + controles |
| gui-libs/wlroots | 0.20.2 | Dependência de gamescope |
| gui-libs/libdecor | 0.2.5 | Dependência de gamescope |
| sys-auth/seatd | 0.9.3-r1 | Dependência de gamescope |
| media-libs/imgui | 1.91.6-r2 | Dependência de mangohud (GURU) |
| media-libs/implot | 0.16-r3 | Dependência de mangohud (GURU) |
| dev-libs/libfmt | 12.1.0 | Dependência de mangohud |
| dev-libs/spdlog | 1.17.0 | Dependência de mangohud |
| media-libs/glew | 2.2.0-r1 | Dependência de imgui |
| media-libs/glu | 9.0.3 | Dependência de imgui |
| virtual/glu | 9.0-r2 | Dependência de imgui |
| virtual/opengl | 8 | Dependência de imgui |
| media-libs/glm | 1.0.3 | Dependência de gamescope |
| dev-libs/stb | 20240201-r1 | Dependência de gamescope |
| media-libs/shaderc | 2026.4 | Dependência de mpv |
| media-libs/libplacebo | 7.387.0 | Dependência de mpv |
| app-i18n/uchardet | 0.0.8 | Dependência de mpv |
| dev-lang/luajit | 2.1.1787165859 | Dependência de mpv (lua) |
| x11-libs/libXScrnSaver | 1.2.5 | Dependência de mpv |
| x11-libs/libXpresent | 1.0.2 | Dependência de mpv |
| acct-group/gamemode | 0-r2 | Grupo do gamemode |

### Decisões de licenciamento e integridade

- mangohud/imgui/implot: MIT (GURU overlay, 3 pacotes locais — não adicionados ao Core)
- gamescope: GPL-2.0+ (gui-wm/gamescope, gentoo)
- gamemode: GPL-2.0 (games-util/gamemode, gentoo)
- mpv: GPL-2.0+ (media-video/mpv, gentoo)
- libsdl2: zlib (media-libs/libsdl2, gentoo)
- Integridade: `sha256sum --strict --check SHA256SUMS` OK; `zstd -t` OK; `tar -tf` OK; `check-stage4.py` OK (9 apps Core presentes)

### Testes executados

| Teste | Resultado |
|---|---|
| Locks A06 (packages.lock, media.lock, stage4.lock) | OK — segunda aquisição recusada (exit 1) |
| `emerge --pretend` gamescope/mpv/gamemode | 16 pacotes resolvidos, 0 backtrack |
| `emerge --pretend` mangohud (após overlay local) | 9 pacotes resolvidos, 0 backtrack |
| `zstd -t` Stage 4 Full | OK (10 999 470 080 B) |
| `tar -tf` Stage 4 Full | OK (489 675 arquivos) |
| Binários presentes | gamescope, mpv, mangohud, gamemoded, libMangoHud* |
| `sha256sum --strict --check SHA256SUMS` | OK (stage4, ISO Full, ISO Recovery) |
| `stage4.sha256` | OK |
| `file` ISOs | ISO 9660 CD-ROM, PRATA_FULL / PRATA_RECOVERY, bootable |
| El Torito UEFI | Full e Recovery com boot img UEFI |
| Conteúdo ISO Full (/prata) | stage4 Full, k0, k1, nvidia-k2, SHA256SUMS |

### Pendências transferidas

- Regressão de build na Builder (flock em build-packages.sh/build-media.sh) — C02 executado; flock validado, mas regressão completa de build-packages.sh não executada (não houve recompilação de pacotes Core)
- Homologação da Full em Testing VM (03.3/03.4) — Fase C
- Homologação Core publicada imutável (03.5) — Fase C
- Testes de hardware físico (Fase D) — pendentes

## Auditoria estática da Full (2026-12-05)

### Kernels K0/K1/K2

| Item | K0 | K1 | K2 |
|---|---|---|---|
| Versão | 6.18.65-gentoo-dist-bin | 6.18.65-gentoo-prata-k1 | 6.18.65-gentoo-prata-k2 |
| Propósito | Live/recuperação | Virtual/testing | Físico/produção |
| Initramfs | dracut, btrfs+usb-storage+xhci_pci+mptspi+vmw_pvscsi+ahci, sem microcode/NVIDIA | dracut, btrfs+mptspi+vmw_pvscsi+ahci, sem microcode/NVIDIA | dracut, early-microcode AuthenticAMD + NVIDIA force-drivers + firmware gsp_ga10x/gsp_tu10x + modprobe.d/90-prata-nvidia-k2.conf |
| Arquivos | 6000 | 4242 | 4968 |
| Módulos NVIDIA | — | — | updates/nvidia/ (nvidia.ko, nvidia-drm.ko, nvidia-modeset.ko, nvidia-peermem.ko, nvidia-uvm.ko) |

### Controles Xbox

- xpad.ko presente em K0 e K1 (CONFIG_JOYSTICK_XPAD=m)
- K1/K2 configs: CONFIG_JOYSTICK_XPAD=m, CONFIG_JOYSTICK_XPAD_FF=y, CONFIG_JOYSTICK_XPAD_LEDS=y, CONFIG_RC_XBOX_DVD=m
- udev: 60-game-input.rules (85 regras: Xbox One Elite 2 045E:0B22, DualShock 3/4, DualSense, Valve, VR), 60-game-vr.rules
- steam-input.conf (uinput) presente no stage4
- game-device-udev-rules-20260625 instalado
- gamemoded + polkit rules + limits.d/10-gamemode.conf + sysusers.d/gamemode.conf

### Integração Gamescope/GameMode/MangoHud + Steam Flatpak

- Steam Flatpak: com.valvesoftware.Steam 1.0.0.87, Freedesktop Platform 26.08, i386 compat, desktop file + actions
- gamescope 3.17.0: gamescope, gamescopectl, gamescopereaper, gamescope-type, libVkLayer_FROG_gamescope_wsi_x86_64.so, scripts Steam Deck
- gamemoded 1.8.2: gamemoded, gamemodelist, gamemoderun, systemd user service dbus-activated, polkit rules, limits.d
- mangohud 0.8.4: mangohud (LD_PRELOAD wrapper), libMangoHud.so/opengl/shim
- Integração proposta: wrappers de usuário (gamemoderun/mangohud/gamescope). A presença no host não demonstra visibilidade no sandbox Flatpak. Validar mecanismos compatíveis com runtime/extensões e arquiteturas efetivas do Steam, execução Proton, overlay, GameMode e Gamescope; não ampliar permissões indiscriminadamente. Testar funcionamento e fallback, com GPU física quando necessário.

### K2 e módulos NVIDIA no payload

- k2-nvidia.tar.zst (621 MB): K2 kernel + initramfs (109 MB) + módulos NVIDIA em updates/nvidia/ + firmware
- nvidia-k2 bundle (755 MB): binpkgs (nvidia-drivers-595.112.07-r2-1.gpkg.tar + egl-gbm/wayland/wayland2/x11/libpciaccess), profile (graphics.conf VIDEO_CARDS=nvidia, modprobe.conf, package.use, package.license, package.mask, install-profile.sh), install.sh (offline, sha256sum --strict -c SHA256SUMS)
- ISO Full /prata: gentoo-prata-full-stage4.tar.zst + k0.tar.zst + k1.tar.zst + nvidia-k2-595.112.07.tar + SHA256SUMS (verificado)

### Rastreabilidade das alterações não commitadas

| Arquivo | Alteração | Uso no build |
|---|---|---|
| build/build-stage4.sh | PRATA_PROFILE/PRATA_SOURCE_ROOT/PRATA_MEDIA_WORK | C02 (Full) |
| build/build-media.sh | PRATA_PROFILE/PRATA_MEDIA_WORK/PRATA_MEDIA_RELEASE + flock | C02 (Full) + A06 |
| build/build-packages.sh | flock | A06 (não usado no build Full) |
| docs/fase-13-full-manifest.md | Novo | C01/C02 |
| ROADMAP.md | C01/C02/auditoria | Documentação |
| Makefile, build/preflight.sh | A06 | Não usados no build Full |

Alterações CRLF→LF pré-existentes (docs/*, manifests/*, tests/*, installer/*) não usadas no build Full. installer/engine/src/executor_events.rs é trabalho de outro agente — não tocado.

### Pendências de homologação

UEFI boot, instalação offline, boot sem ISO, login, apps/BL-001, DHCP/DNS/HTTPS e áudio: homologação em VM na Fase C, com regressões Core/Recovery separadas (03.5/03.6) e nova Core (C03). Jogos, FPS, aceleração real e CUDA/IA opcional: Fase D, com hardware físico e cargas autorizadas. CUDA Toolkit não é requisito da primeira Full. A integração definitiva aguarda a Fase B.

## Próximo passo

**Frente prioritária em 06/12/2026: Installer v0.2 (Fase B).** 02.4-N.1–N.5 validadas; N.6 preparada para aplicação e revisão pelo operador; N.7 (encerramento formal) pendente. 02.5 é o próximo checkpoint funcional após N.7, com launcher de teste e sem escrita real; 02.3 permanece bloqueada. ISO QA v2 construída, transferida e homologada nos três cenários reais, sem substituição manual de binários; contadores de escrita e descarte zerados nos dois discos no ensaio completo. Core/Full futuras ainda não reconstruídas com a correção. Ver `docs/qa-polkit-02.4.md` para evidências, hashes e limites.

**Frente secundária:** C02.1 permanece parcial. A Builder está acessível por SSH via WSL2 (231 GiB livres e 21 GiB de RAM na verificação de 06/12); isso remove o impedimento histórico de acesso, mas não autoriza build concorrente nem comprova resolução de dependências. Seguir a prioridade do ROADMAP e usar diretório/perfil isolado. Não declarar homologação física nem v1.0.

---

## C02.1 — Complementação funcional da ISO Full (2026-12-05, correções finais)

**Status em 06/12/2026: parcial — preparado para validação Portage; NÃO compilado, NÃO gerado Stage 4/ISO C02.1.** Nenhum pacote foi instalado ou recompilado nesta complementação segundo as evidências disponíveis. A Full de 853 registros corresponde ao C02, não ao C02.1. Preservar os artefatos Core/Full/Recovery existentes. A presença das configurações foi documentada em 05/12; a versão atual do checkout ainda deve ser reconfirmada.

### Auditoria do manifesto existente (853 registros — Full C02)

| Requisito | Status | Evidência |
|---|---|---|
| app-editors/nano | ✓ presente | `app-editors/nano-9.2` |
| dev-vcs/git | ✗ ausente | apenas `dev-libs/libgit2-1.9.7` (biblioteca, não o cliente git) |
| net-misc/curl | ✓ presente | `net-misc/curl-8.23.0-r1` |
| net-misc/wget | ✓ presente | `net-misc/wget-1.25.0-r3` |
| sys-process/htop | ✗ ausente | — |
| app-shells/bash-completion | ✗ ausente | — |
| net-misc/openssh | ✓ presente | `net-misc/openssh-10.6_p2` |
| app-misc/ca-certificates | ✓ presente | `app-misc/ca-certificates-20260816.3.131.1-r1` |
| x11-misc/xdg-utils | ✓ presente | `x11-misc/xdg-utils-1.2.1-r11` |
| media-video/ffmpeg | ✓ presente | `media-video/ffmpeg-8.1.3-r1` (sem USE flags de codecs adicionais) |
| media-libs/gstreamer | ✗ ausente | — |
| media-plugins/gst-plugins-meta | ✗ ausente | — |
| media-fonts/corefonts | ✗ ausente — BLOQUEADO | ver seção de licenças |
| media-fonts/noto | ✓ presente | `media-fonts/noto-20261101` |
| media-fonts/noto-emoji | ✓ presente | `media-fonts/noto-emoji-20260924` |
| app-arch/unrar | ✗ ausente | — |
| app-arch/7zip | ✗ ausente | — |
| app-arch/zip | ✗ ausente | — |
| app-arch/unzip | ✓ presente | `app-arch/unzip-6.0_p31-r1` |
| sys-fs/ntfs3g | ✗ ausente | — (driver kernel ntfs3 não verificado no snapshot) |
| sys-fs/exfatprogs | ✗ ausente | — |
| sys-fs/dosfstools | ✗ ausente | — |
| sys-fs/btrfs-progs | ✓ presente | `sys-fs/btrfs-progs-7.1-r1` |
| net-misc/networkmanager | ✓ presente | `net-misc/networkmanager-1.58.1-r3` |
| net-wireless/wpa_supplicant | ✓ presente | `net-wireless/wpa_supplicant-2.11-r4` |
| net-wireless/bluez | ✓ presente | `net-wireless/bluez-5.87` |
| kde-plasma/bluedevil | ✗ ausente | — |
| sys-fs/udisks2 | ✗ ausente | — |
| media-libs/libmtp | ✗ ausente | — |
| kde-apps/kio-extras | ✓ presente | `kde-apps/kio-extras-26.08.3` (sem USE flag mtp) |
| kde-frameworks/solid | ✓ presente | `kde-frameworks/solid-6.31.0` |
| sys-apps/flatpak | ✓ presente | `sys-apps/flatpak-1.18.4` |
| kde-plasma/xdg-desktop-portal-kde | ✓ presente | `kde-plasma/xdg-desktop-portal-kde-6.7.6` |
| sys-apps/xdg-desktop-portal | ✓ presente | `sys-apps/xdg-desktop-portal-1.20.4-r1` |
| kde-frameworks/kwallet | ✓ presente | `kde-frameworks/kwallet-6.31.0` |
| kde-plasma/kwallet-pam | ✓ presente | `kde-plasma/kwallet-pam-6.7.6` |
| sys-apps/nvme-cli | ✗ ausente | — |
| sys-apps/lm-sensors | ✓ presente | `sys-apps/lm-sensors-3.6.2` |
| sys-apps/pciutils | ✗ ausente | — |
| sys-apps/usbutils | ✗ ausente | — |
| app-emulation/open-vm-tools | ✗ ausente | exclusivo do perfil virtual K1 (ver seção K1) |

### Configurações Portage preparadas (correções finais)

- `config/portage/package.use/full-complete` — USE flags verificados contra os ebuilds do snapshot fixado. gpl restaurado (default-on no ebuild); x264/x265 habilitados (REQUIRED_USE exige gpl); fdk explicitamente desabilitado (all-rights-reserved + @nonfree + bindist com gpl). AAC nativo; NVENC/NVDEC via nvenc; objetivo de build GPL-2+ sem nonfree; verificar licenças efetivas e condições de distribuição. Nenhum flag inexistente. Ver matriz de codecs abaixo.
- `packages/full-complete.txt` — lista declarativa de pacotes novos (28 pacotes, Full). NÃO substituir `packages/base.txt` nem os artefatos existentes.
- `packages/full-complete-k1.txt` — lista declarativa K1-only (open-vm-tools). NÃO instalar no K2 físico.
- `build/build-packages.sh` — grupos `full` e `full-k1` leem as listas declarativas (`grep -vE '^\s*(#|$)'`). `full` = Full; `full-k1` = Full + K1-only.
- `build/build-stage4.sh` — `full-complete` package.use e políticas declarativas instalados APENAS no perfil Full (`profile == full`); perfis Core e Recovery NÃO são afetados.

### Matriz de suporte aos codecs (correções finais)

**FFmpeg (media-video/ffmpeg 8.1.3-r1)** — flags válidas do ebuild: `X alsa amf amr amrenc appkit bluray bs2b bzip2 cairo cdio chromaprint chromium codec2 cuda-clang dav1d doc drm dvd fdk flite fontconfig frei0r fribidi gcrypt gme gmp gnutls gpl gsm iec61883 ieee1394 jack jpeg2k jpegxl kvazaar ladspa lame lcms libaom libaribb24 libass libcaca libilbc liblc3 libplacebo librtmp libsoxr lv2 lzma modplug nvenc ocr openal opencl opencolorio opengl openh264 openmpt openssl opus pulseaudio qrcode qsv quirc rabbitmq rav1e rist rubberband samba sdl snappy sndio soc sofa speex srt ssh svg svt-av1 theora truetype twolame v4l vaapi vdpau verify-sig vidstab vmaf vorbis vpx vulkan webp x264 x265 xml xvid zeromq zimg zlib zvbi`.

**Build GPL-2+ (configuração pretendida, sujeita a validação de licenças)**: `gpl x264 x265 dav1d libaom vpx webp opus vorbis lame nvenc -fdk`. gpl restaurado (default-on no ebuild); x264/x265 habilitados (REQUIRED_USE exige gpl — satisfeito); fdk explicitamente desabilitado (all-rights-reserved + @nonfree + bindist com gpl). Sem libmpeg2/heif/jpeg/png/aac/ac3/nvdec (flags inexistentes).

**NVDEC**: habilitado pelo flag `nvenc` — o ebuild mapeia `nvenc:cuvid,ffnvcodec,nvdec,nvenc` → configure `--enable-cuvid --enable-ffnvcodec --enable-nvdec --enable-nvenc`. Não existe flag `nvdec` separada.

A matriz abaixo descreve capacidades previstas e bibliotecas identificadas na auditoria histórica. Os símbolos ✓ não comprovam codecs habilitados no binário C02 nem funcionamento no futuro C02.1. Conferir `ffmpeg -buildconf`, `ffmpeg -encoders`, `ffmpeg -decoders`, `ffmpeg -formats`, `ffmpeg -hwaccels`, plugins GStreamer e amostras reais após o build.

| Codec / formato | Biblioteca | Modo previsto | Estado documental |
|---|---|---|---|
| H.264/AVC | libx264 (encode); nativo (decode) | encode/decode ✓ | ✓ |
| H.265/HEVC | libx265 (encode); nativo (decode) | encode/decode ✓ | ✓ |
| AV1 | libaom 3.12.1 ✓ (encode) + dav1d 1.5.4 ✓ (decode) | encode/decode ✓ | ✓ |
| VP8/VP9 | libvpx (ausente) | encode/decode ✗ | pendente |
| MPEG-2 | nativo | decode ✓ | ✓ |
| AAC | nativo (encode/decode) | ✓ | ✓ |
| MP3 | lame 3.100-r3 ✓ (encode); nativo (decode) | encode/decode ✓ | ✓ |
| FLAC | nativo | ✓ | ✓ |
| Opus | opus 1.5.2 ✓ | ✓ | ✓ |
| Vorbis | libvorbis 1.3.7-r2 ✓ | ✓ | ✓ |
| AC3 | nativo | ✓ | ✓ |
| JPEG | nativo | ✓ | ✓ |
| PNG | nativo | ✓ | ✓ |
| WebP | libwebp 1.6.0 ✓ | ✓ | ✓ |
| AVIF | libavif 1.3.0 ✓ (kimageformats, não ffmpeg) | ✓ (via Qt/KDE) | ✓ |
| HEIF | libheif (ausente); verificar suporte efetivo no FFmpeg e Qt/KDE da revisão | ✗ | pendente |
| MP4/MKV/AVI/MOV | nativo | ✓ | ✓ |
| WebM | contêiner; codecs dependem da combinação usada | verificar mux/demux e codecs | pendente |
| NVENC/NVDEC | nvenc flag (headers nv-codec-headers) | compilação prevista; execução depende de driver/GPU | pendente de build e teste físico |

**GStreamer (media-libs/gstreamer + media-plugins/gst-plugins-meta)** — flags válidas do ebuild do gst-plugins-meta: `a52 aac alsa cdda dts dv dvb dvd ffmpeg flac jack lame libass modplug mp3 mpeg ogg opus oss pulseaudio taglib theora v4l vaapi vcd vorbis vpx wavpack X x264`. Flags usados: `aac flac lame mpeg mp3 ogg opus vorbis vpx x264 vaapi`. x264 restaurado (H.264 encode nos plugins; conferir licenças e obrigações da combinação efetiva). jpeg/png/webp/avif/heif/x265 NÃO são flags do gst-plugins-meta — vêm de gst-plugins-good/bad (não listados aqui).

**Distinção explícita** (capacidades previstas, não testes executados; MP4/MKV/AVI/MOV são contêineres): codecs **nativos** (H.264/H.265/MPEG-2/AAC/FLAC/AC3/JPEG/PNG/MP4/MKV/AVI/MOV) não exigem flag nem biblioteca; codecs **externos** (AV1 via libaom/dav1d, VP8/VP9 via libvpx, WebP via libwebp, Opus, Vorbis, MP3 via lame, H.264 via x264, H.265 via x265, NVENC/NVDEC via nvenc) exigem flag + biblioteca; **encoding vs decoding**: H.264/H.265 decode nativo, encode via x264/x265 (gpl); AV1 encode via libaom, decode via dav1d; MP3 encode via lame, decode nativo; NVENC/NVDEC via nvenc (headers nv-codec-headers).

**Obrigações de redistribuição GPL** (build GPL-2+):
- GPL-2+ permite redistribuição sujeita ao cumprimento das condições aplicáveis.
- Obrigações: (a) manter os avisos de copyright e licença; (b) cumprir as condições aplicáveis de disponibilização do código-fonte correspondente, incluindo patches e scripts necessários; a existência de distfiles upstream não comprova cumprimento; (c) não impor restrições adicionais; (d) marcar arquivos modificados.
- A configuração pretende evitar nonfree (sem fdk/@nonfree); verificar as licenças do conjunto efetivamente resolvido. O flag `gpl` habilita código GPL-2+ (redistribuível). O fdk (all-rights-reserved + @nonfree) é explicitamente desabilitado.
- AVIF/HEIF: verificar suporte efetivo no FFmpeg e na pilha Qt/KDE; libavif/libheif e kimageformats são caminhos considerados. Não presumir suporte nem ausência apenas pela lista de USE flags.

### Política declarativa de serviços (correções finais)

`config/services/prata-service-policy.txt` — fonte declarativa da política de serviços do payload Full. Distingue unidades de **sistema** e de **usuário**:

**Unidades de SISTEMA** (systemctl --root):
| Serviço | Estado | Mecanismo |
|---|---|---|
| NetworkManager.service | enable | systemd (build-stage4.sh, todos os perfis) |
| bluetooth.service | available (estado pretendido; confirmar) | política Full, sem habilitação permanente presumida; resolver divergência com registro histórico de `enable` antes do build |
| sshd.service | disable | systemd (build-stage4.sh, todos os perfis) |
| udisks2.service | on-demand | dbus-activated (não em build-stage4.sh) |

**Unidades de USUÁRIO** (systemctl --root --global):
| Serviço | Estado | Mecanismo |
|---|---|---|
| pipewire.socket | enable | systemd (build-stage4.sh, todos os perfis) |
| pipewire-pulse.socket | enable | systemd (build-stage4.sh, todos os perfis) |
| wireplumber.service | enable | systemd (build-stage4.sh, todos os perfis) |
| gamemoded.service | on-demand | dbus-activated (user service; NÃO em build-stage4.sh) |

**Não-systemd** (wrappers de usuário, nível de sessão):
| Serviço | Estado | Mecanismo |
|---|---|---|
| mangohud | on-demand | LD_PRELOAD wrapper (nível de usuário) |
| gamescope | on-demand | wrapper do Steam Flatpak (nível de usuário) |
| gamemode | on-demand | gamemoderun (nível de usuário) |

**VM** (exclusivo do perfil virtual K1, VMware):
| Serviço | Estado | Mecanismo |
|---|---|---|
| open-vm-tools | k1-only | NÃO instalar no K2 físico; ativar somente no VMware |

### Auto-montagem do Plasma (correções finais)

`config/kde/kded_device_automounterrc` — configuração **nativa** do KDE Plasma (kded_device_automounter), sem daemon próprio:

- `AutomountEnabled=true` — auto-montagem habilitada
- `AutomountOnPlugin=true` — montar quando conectado (On Attach)
- `AutomountOnLogin=false` — não montar na inicialização (apenas quando conectado)
- `AutomountUnknownDevices=true` — montar todos os dispositivos removíveis (não apenas os "remembered")

Mecanismo nativo: kded (KDE daemon) + kded_device_automounter + udisks2 (on-demand, dbus-activated). Requisito de aceite: apenas mídia removível (USB, SD etc.) deve ser montada automaticamente; partições internas, ESP e mídia protegida (LUKS/BitLocker) não devem ser montadas ou desbloqueadas automaticamente. Sem auto-exec/autorun. As opções preparadas não comprovam sozinhas essa restrição; testar mídia conhecida/desconhecida e classificação de discos no sistema instalado, sem usar discos físicos de produção.

### Editor padrão de terminal (C02.1)

`config/env.d/00-prata-editor.conf` + `config/profile.d/00-prata-editor.sh` — EDITOR=nano para shells interativos (configurado via /etc/profile.d/00-prata-editor.sh no Stage 4, APENAS perfil Full).

### Bash Completion para sessões interativas (C02.1)

`config/profile.d/bash-completion.sh` — habilita bash-completion apenas em shells interativos (guard `$- == *i*`). Instalado em /etc/profile.d/bash-completion.sh no Stage 4 (APENAS perfil Full).

### Matriz de compatibilidade dos controles (revisão corretiva)

| Controle | Kernel | Userspace | Status |
|---|---|---|---|
| Xbox 360/One/Series | CONFIG_JOYSTICK_XPAD=m (K1/K2) | xpad.ko presente; CONFIG_JOYSTICK_XPAD_FF=y, CONFIG_JOYSTICK_XPAD_LEDS=y | ✓ parcial (FF/LEDS confirmados) |
| DualShock 4/DualSense | hid-playstation (base Gentoo) | udev rules 60-game-input.rules (85 regras) | ✓ parcial |
| GameSir | hid-generic/hidraw | udev rules | ✗ pendente (sem regras específicas) |
| Controles genéricos XInput/HID | hid-generic/evdev/uinput | steam-input.conf (uinput) | ✓ parcial |
| Steam Input | uinput (modules-load.d/steam-input.conf) | steam-input.conf | ✓ |

**Requisitos de driver/firmware/udev (auditoria estática)**:

- xpad (Xbox): CONFIG_JOYSTICK_XPAD=m, CONFIG_JOYSTICK_XPAD_FF=y, CONFIG_JOYSTICK_XPAD_LEDS=y — K1/K2
- hid-microsoft: CONFIG_HID_MICROSOFT (base Gentoo) — suporte HID Microsoft a verificar por modelo; não constitui prova de suporte ao adaptador Xbox Wireless proprietário
- hid-generic: CONFIG_HID_GENERIC (base Gentoo) — controles genéricos
- hid-playstation: CONFIG_HID_PLAYSTATION (base Gentoo) — DualShock/DualSense
- uinput: CONFIG_UINPUT=m (K0/K1/K2 via steam-input.conf) — Steam Input
- evdev: CONFIG_INPUT_EVDEV (base Gentoo) — eventos de entrada
- hidraw: CONFIG_HID_RAW (base Gentoo) — acesso raw a HID
- force feedback: CONFIG_JOYSTICK_XPAD_FF=y (K1/K2) — feedback de força Xbox
- udev rules: 60-game-input.rules (85 regras) + 60-game-vr.rules (game-device-udev-rules-20260625)
- Steam Input: uinput (modules-load.d/steam-input.conf)
- xpadneo e suporte ao Xbox Wireless Adapter proprietário: necessidade a decidir conforme modelo e transporte (USB, Bluetooth, adaptador dedicado). Não presumir cobertura pelo xpad/hid-microsoft; validar controles reais, force feedback e reconexão antes de declarar suporte.
- GameSir: per protocols (hid-generic/hidraw) — sem regras específicas; pendente

### open-vm-tools: exclusivo do perfil virtual K1

`packages/full-complete-k1.txt` — lista declarativa K1-only. open-vm-tools NÃO instalado no K2 físico. Mecanismo: grupo `full-k1` em build/build-packages.sh (Full + K1-only). Não listar em packages/full-complete.txt (Full compartilhado).

**Disponibilidade offline (requisito ainda não demonstrado)**: o grupo `full-k1` foi preparado para incluir open-vm-tools; definir como o payload compartilhado oferece os binpkgs e dependências offline ao destino virtual K1 (ou variante de Stage 4 separada, com manifesto e confiança próprios). Não incluir o pacote no sistema K2 físico. Validar seleção, ausência no K2 e instalação offline no K1; a lista declarativa por si só não implementa o fluxo.

**Ativação somente no VMware (pendente de integração)**: o Stage 4 compartilhado não deve habilitar serviços VMware. A instalação/ativação deve ser implementada na etapa autorizada de integração do Installer, com validação do ambiente virtual e identificação dos nomes reais das unidades (na Testing, `vmtoolsd.service` e `vgauthd.service` foram validadas). Não assumir `open-vm-tools.service` como nome válido sem conferir o pacote. Não modificar o Installer durante C02.1 sem coordenação com a Fase B. A instalação de ferramentas na Testing para QA não comprova integração na Full.

**Flags válidas do ebuild (X +deploypkg +dnet doc +fuse gtkmm +icu multimon pam +resolutionkms +ssl +vgauth)**: `X deploypkg resolutionkms` (sem gtkmm/pam/ssl — não exigidos).

### Perfis Core e Recovery — não afetados

- `full-complete` package.use: instalado APENAS no perfil Full (`profile == full`) — Core e Recovery NÃO recebem.
- Políticas declarativas (service-policy.txt, kded_device_automounterrc, editor.conf, bash-completion.sh, 00-prata-editor.sh): instaladas APENAS no perfil Full — Core e Recovery NÃO recebem.
- Bluetooth: restrito à política Full. O registro de 05/12 menciona `enable`, mas a tabela declarativa indica `available`; confirmar configuração efetiva e alinhar script/política antes de compilar. Não alterar Core/Recovery. Proposta conservadora: disponível sob demanda, sem habilitação permanente automática até confirmação do operador.
- Manifesto stage4.manifest: `full-complete` package.use incluído APENAS no perfil Full.
- Grupos `full`/`full-k1` em build-packages.sh: novos; grupos existentes (toolchain, base, graphics, multimedia, desktop) NÃO são afetados.
- Política de serviços (NetworkManager/sshd/pipewire/wireplumber): aplicada a todos os perfis (Core e Full) — mesma como antes (sem alteração).

### Licenças aplicáveis (correções finais)

| Pacote | Licença | Decisão |
|---|---|---|
| media-fonts/corefonts | MSttfEULA (EULA restritivo) | BLOQUEADO — ver abaixo |
| app-arch/unrar | unRAR (free utility, não OSI) | Aceito na configuração proposta; redistribuição condicionada à verificação dos termos efetivos |
| app-arch/7zip | LGPL-2/BSD | Aceito |
| app-arch/zip | Info-ZIP (BSD-like) | Aceito |
| media-plugins/gst-plugins-meta | metapackage | Aceito |
| app-emulation/open-vm-tools | LGPL-2.1 | Aceito (exclusivo K1) |
| kde-plasma/bluedevil | GPL-2 | Aceito |

**unrar (app-arch/unrar)**: decisão histórica de incluir junto com 7zip, aceitando `unRAR` de forma específica para o pacote. A aceitação Portage não equivale a autorização de redistribuição: conferir os termos efetivos da versão, avisos, restrições e compatibilidade com a distribuição pretendida antes de incluir na ISO compartilhada. Não substituir silenciosamente a seleção aprovada.

### Bloqueio: media-fonts/corefonts (MSttfEULA)

A interpretação histórica do EULA MSttfEULA admite redistribuição sob condições; os termos efetivos não foram revalidados nesta atualização. A política conservadora permanece:
- O EULA é restritivo e não é aceito por padrão pelo Gentoo (ACCEPT_LICENSE padrão exclui MSttfEULA).
- A ISO é um artefato de distribuição que pode ser compartilhado; a interpretação conservadora é bloquear a incorporação direta.
- **Decisão:** NÃO incorporar corefonts na ISO por padrão. Fontes solicitadas (Arial, Times New Roman, Verdana, Courier New, Georgia, Trebuchet MS, Comic Sans MS, Impact, Webdings, Andale Mono) NÃO são substituídas silenciosamente — estão registradas como bloqueadas.
- **Instalação posterior (opcional):** confirmar fonte legítima e termos vigentes, aceitar o EULA individualmente e configurar a licença apenas para `media-fonts/corefonts` antes de `emerge`. Não ampliar `ACCEPT_LICENSE` globalmente nem incorporar o pacote à ISO por padrão.

### Estimativa de impacto no armazenamento

| Componente | Estimativa |
|---|---|
| dev-vcs/git + deps | ~50–80 MB |
| sys-process/htop | ~2 MB |
| app-shells/bash-completion | ~5 MB |
| media-libs/gstreamer + gst-plugins-meta | ~80–150 MB |
| app-arch/unrar + 7zip + zip | ~10 MB |
| sys-fs/ntfs3g + exfatprogs + dosfstools | ~5 MB |
| sys-fs/udisks2 | ~5 MB |
| media-libs/libmtp + kio-extras mtp | ~5 MB |
| kde-plasma/bluedevil | ~5 MB |
| sys-apps/nvme-cli + pciutils + usbutils | ~5 MB |
| app-emulation/open-vm-tools (K1 apenas) | ~30–50 MB |
| **Total (Full, sem corefonts)** | **~200–350 MB** |
| **Total (com corefonts, se desbloqueado)** | **+~30–50 MB** |

### Pendências de compilação e homologação

1. **Portage** — Builder acessível desde 06/12, mas `emerge --pretend` do C02.1 NÃO executado. Validar listas, USE, licenças, deps e impacto no ambiente Full isolado; revisar bloqueios e alterações propostas antes de autorizar build.
2. **Escopo/rebuild** — decisão do operador: incluir C02.1 na primeira Full ou adiar explicitamente seus itens não obrigatórios. Se incluído, compilar apenas o necessário, gerar novo Stage 4/ISO candidata em diretórios separados, validar integridade e registrar novos manifestos. NÃO executado.
3. **corefonts** — bloqueado pela política de licença (fora da ISO padrão); não é bloqueio para a Full sem fontes proprietárias.
4. **NTFS3** — verificar `CONFIG_NTFS3_FS` nos kernels K0/K1/K2 efetivamente empacotados e distinguir driver de kernel de `ntfs3g` em userspace; testar leitura/escrita em mídia descartável e fallback conforme escopo.
5. **Bluetooth** — resolver `available` versus `enable`; validar política e operação quando houver dispositivo compatível.
6. **open-vm-tools** — implementar/validar instalação offline e ativação exclusiva K1/VMware, sem pacote/serviço no K2 físico; integração Installer coordenada e autorizada.
7. **Testes funcionais** — Full definitiva em VM independente (03.3/03.4); validar também wrappers Steam Flatpak, codecs, serviços, automount, MTP, arquivos compactados e periféricos conforme itens incluídos; GPU real, controles físicos e aceleração na Fase D.
8. **Locks A06** — regressão completa de `build-packages.sh` ainda pendente; executar no próximo build autorizado pertinente, sem recompilar a Core apenas para testar o lock.

### Testes executados

| Teste | Resultado |
|---|---|
| `python3 tests/media/check-stage4.py artifacts/iso/new.20261205-full/gentoo-prata-full-stage4.tar.zst` | OK — Stage 4 sem identidade de máquina, credenciais ou chaves de host; 9 apps Core presentes |
| `git status --short` | Working tree com alterações CRLF→LF pré-existentes; novos arquivos C02.1 (não commitados) |
| `bash -n build/build-packages.sh` / `bash -n build/build-stage4.sh` | OK — sintaxe válida |
| grep das listas declarativas | OK — 28 pacotes Full + 1 K1 (open-vm-tools) |
| Verificação de perfis Core/Recovery | OK — full-complete e políticas declarativas instalados APENAS no perfil Full |

### Riscos e limitações

- Nenhuma compilação C02.1 foi executada; nenhuma resolução final de dependências foi demonstrada; nenhum pacote C02.1 foi instalado. Não extrapolar os testes do C02 para essa complementação.
- Os nomes de pacotes foram verificados via documentação oficial do Gentoo (snapshot fixado), não via `emerge --pretend` na Builder.
- O `build/build-stage4.sh` agora instala `full-complete` package.use + políticas declarativas — mas apenas no perfil Full; o Stage 4 existente não foi modificado.
- O `packages/full-complete.txt` é consumido pelo grupo `full` em build/build-packages.sh — mas apenas no perfil Full; o rootfs existente não foi modificado.
- open-vm-tools: instalação offline e ativação seletiva K1/VMware dependem da integração autorizada do Installer — NÃO implementadas aqui.


## Gate de integração e homologação (atualizado em 06/12/2026)

Não substituir IDs normativos nem relaxar critérios de `docs/prata-installer-v0.2.md`. Os checkpoints complementares do ROADMAP não equivalem a entregas do Installer.

| ID | Estado atual | Condição para aceite / avanço |
|---|---|---|
| C01 | operacional | Composição aprovada, exclusões preservadas |
| C02 | operacional | Candidata de engenharia construída; manifestos e integridade verificados estaticamente |
| C02.1 | parcial | Decisão de escopo registrada; requisitos incluídos validados; rebuild separado se autorizado |
| Fase B | em execução | QA v2 homologada; N.6/N.7 pendentes de aplicação/encerramento; 02.3 bloqueada; concluir critérios v0.2 antes de integração definitiva |
| 03.1 | pendente | Após C02 e B: congelar payload Full escolhido, validar referência assinada, edição, adulteração e capacidade antes de gravar |
| 03.2 | pendente | Empacotar Installer/Engine, D-Bus, Polkit, referência oficial e payload Full; registrar manifesto e SHA-256 da nova ISO |
| 03.3 | pendente | UEFI em VM independente, Plasma Wayland, Installer conectado ao Engine e mídia própria protegida |
| 03.4 | pendente | Instalação offline pela UI em VMDK descartável autorizado; boot sem ISO até Plasma e conferência do manifesto Full |
| 03.5 | pendente | Revalidar Core original publicada, hash imutável, UEFI, instalação offline e boot sem ISO |
| 03.6 | pendente | Revalidar Recovery original publicada, restaurar @root e ESP preservando @home; fsck.fat -n com ESP desmontada antes/depois; boot e evidência de eventual marcador |
| C03 | pendente | Homologar nova Core de 828 registros separadamente: UEFI, adulteração sem escrita, instalação offline, boot sem ISO, login, 9 apps/BL-001, DHCP/DNS/HTTPS após reboot e áudio |
| D01–D04 | pendente / D01 bloqueado | Homologação física após Full em VM, autorização explícita e gates de segurança |

**Gate Full funcional:** A05 e C01–C02 operacionais, Fase B validada (inclusive confiança oficial 02.3), decisão C02.1 registrada e requisitos obrigatórios do payload final validados, 03.1–03.6 aprovadas em VM. C03 deve ser concluído antes de promover a nova Core ou declará-la homologada. A regressão completa dos locks A06 é necessária para declarar a infraestrutura de build integralmente validada. Não confundir essas condições com homologação física nem com v1.0.

**Procedência e isolamento:** registrar revisão Git e alterações relevantes do working tree, snapshot Gentoo, perfis/USE, overlay, binpkgs, manifesto de pacotes, hashes dos payloads e ISOs, logs e resultados de testes. Conferir integridade contra a origem, sem regenerar checksums para aceitar divergências. Manter Core original, nova Core, Full C02, candidatas posteriores, Recovery e ISO QA em destinos distintos; não promover, substituir nem reconstruir artefatos publicados sem autorização. Nenhuma credencial ou material privado/efêmero de QA entra na release.

**Limite da atualização:** dados históricos preservados conforme a documentação e logs fornecidos. Licenças, flags, suporte real a codecs, serviços, controles e integração Flatpak não foram revalidados no checkout/Builder; as pendências acima impedem tratá-los como comprovados. Nenhum novo build da Full foi executado em 06/12.

### Correção Polkit em revisões futuras

O Stage 4 futuro incorpora os patches versionados por recompilação seletiva no staging. A Full candidata de 05/12 não foi reconstruída; a integração no código não comprova a geração ou homologação da Full definitiva. Não transportar overlay, confiança, autologin ou credenciais de QA para produção. Ver `docs/qa-polkit-02.4.md` para evidências, hashes e limites.
