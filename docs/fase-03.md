# Fase 03 — construção dos pacotes

Concluída em 04/12/2026. Todas as 6 etapas foram executadas. A etapa 6 foi concluída com decisões do usuário: jogos via Flatpak, navegação via firefox-bin (decisão do especialista arquiteto), produtividade via ArtCraft Launcher, IA local recusada.

## Etapas 1–5 (compilação)

- **Etapa 1 — Toolchain:** binutils 2.47, GCC 16.2.1, glibc 2.43, LLVM 23.1.6, Rust 1.99.1. Programas C 32/64 bits e Rust compilaram e executaram em chroot. Log: `/var/tmp/fase03-toolchain.log`. Manifesto: `manifests/fase-03-toolchain-sha256.txt`.
- **Etapa 2 — Base:** systemd, Coreutils, Bash reconstruídos. Log: `/var/tmp/fase03-base.log`.
- **Etapa 3 — Gráficos:** Mesa 26.2.7, DRM, Wayland, Vulkan loader, XWayland. LLVM 22.1.8 instalado ao lado do LLVM 23. Vulkan llvmpipe 32/64 bits funcionou. Log: `/var/tmp/fase03-graphics.log`. Manifesto: `manifests/fase-03-graficos-sha256.txt`.
- **Etapa 4 — Multimídia:** PipeWire 1.6.9, WirePlumber, FFmpeg. Unidades de usuário habilitadas globalmente. Log: `/var/tmp/fase03-multimedia.log`.
- **Etapa 5 — Plasma:** KDE Plasma 6.7.6 (333/333 pacotes), Qt 6.11.3, KDE Frameworks 6.31.0, SDDM 0.21.0. `-browser-integration` desabilitado (decisão do especialista). 451 binpkgs. Log: `/var/tmp/fase03-kde.log`. Manifesto: `manifests/fase-03-kde-sha256.txt`.

## Etapa 6 — Aplicativos (decisão do usuário)

- **Produtividade — ArtCraft Launcher:** v0.3.0+build.19.1 (Apache-2.0). Binários em `/usr/bin/`, desktop file em `/usr/share/applications/`, ícone em hicolor 256x256, licenças em `/usr/share/licenses/craftlauncher/`. Manifesto: `manifests/fase-03-etapa6-artcraft-sha256.txt`. Sem LibreOffice nem Okular (decisão do usuário).
- **Navegação — firefox-bin:** www-client/firefox-bin-161.0.1 (binário, amd64 estável) com `wayland`. gtk+:3 X wayland, cairo X, freetype harfbuzz. 20 pacotes (2 recompilações: freetype, cairo; 18 novos). `-browser-integration` mantido desabilitado. Manifesto: `manifests/fase-03-etapa6-navegador-sha256.txt`. Log: `/var/tmp/fase03-browser.log`.
- **Jogos — Steam via Flatpak:** sys-apps/flatpak-1.18.4 (19 pacotes) + com.valvesoftware.Steam 1.0.0.87 (system-wide). Freedesktop Platform 26.08, Mesa GL/GL32 26.2.8, i386 compat, codecs-extra. Repositório Flathub. Manifesto: `manifests/fase-03-etapa6-flatpak-sha256.txt`. Log: `/var/tmp/fase03-flatpak.log`.
- **IA local — recusada:** nenhum pacote instalado (llama.cpp, Ollama, PyTorch, ComfyUI, CUDA etc.).

## Flags e restrições

- Flags genéricas `-O2 -pipe` (VM não expõe pku/monitor/monitorx/wbnoinvd; znver3 NÃO aplicado).
- Snapshot Gentoo: `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c` (Plasma 6.7.6 estável).
- `-browser-integration` desabilitado (decisão do especialista arquiteto).
- Navegador não usa `abi_x86_32`.
- Steam via Flatpak usa i386 compat (Freedesktop Platform i386).
- Residuos COSMIC removidos (env files, overlay, sound-theme, binpkgs, archive).

## O que NÃO foi feito (futuras fases)

- Kernels personalizados (K0/K1/K2/K3) — Fase 04
- Drivers NVIDIA — Fase 05
- Gaming Stack completo (ProtonUp-Qt, Gamescope, MangoHud, GameMode) — Fase 07
- Stage 4 / ISO / instalador — Fase 13
- Validação em Testing VM / hardware físico — Fase 14/15
- Audio real ainda não foi testado
- NVIDIA física não foi validada (VM não valida GPU física)
- Navegador ainda não foi testado em sessão gráfica
- Steam ainda não foi testado em sessão gráfica

## Pendências

- Configurações de sessão/SDDM ainda não foram validadas em ambiente gráfico
- Audio real (PipeWire) ainda não foi testado
- Binpkgs gerados não foram commitados no Git (manifestos não commitados)
- `packages/fase-03-grupos.txt` corrigido mas não commitado
- `AGENTS.md` modificado pelo usuário (não commitado)
