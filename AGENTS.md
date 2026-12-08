# Gentoo Performance Workstation — especificação v1.0 planejada

> **Transição GNOME + Calamares (G02, 08/12/2026):** nesta branch, `ROADMAP.md` prevalece sobre as decisões antigas de desktop, instalador, tema, contratos específicos do Engine e prioridade da RC1 KDE. O conteúdo histórico abaixo permanece como referência; as regras gerais de segurança, rastreabilidade e preservação dos artefatos continuam válidas. Não executar os builds antigos nem usar os contratos do instalador removido como requisitos de implementação do Calamares.


## 1. Objetivo e princípios

Construir e manter uma infraestrutura própria de engenharia de sistemas para compilar, configurar, atualizar, testar, distribuir e reinstalar continuamente um Gentoo personalizado. Usar o Windows atual para desenvolvimento e testes; produzir uma ISO própria com sistema pré-compilado, configurado e parcialmente validado, não instalar Gentoo convencionalmente para personalizá-lo depois. Concluir a maior parte do trabalho antes da migração física.

- Performance-first: máximo desempenho no hardware-alvo; eliminar componentes desnecessários, não minimizar consumo de recursos.
- Prioridades: jogos > IA local > navegação > renderização.
- Experiência de produtividade inspirada no macOS, com KDE Plasma e aplicações próprias em Rust.
- Construção automatizada, versionada, reproduzível e recuperável; otimizações condicionadas a benchmarks e estabilidade.

## 2. Plataforma de referência e arquitetura

Hardware: Ryzen 7 5700X (Zen 3, 8C/16T); RTX 5060 Ti 16 GB (Blackwell, SM 12.0); 32 GB DDR4-3200 CL16 dual channel (4 módulos); MSI B550M PRO-VDH; SSD NVMe Fanxiang S660 2 TB PCIe 4.0; water cooler 240 mm; monitor Full HD 144 Hz.

Stack: Gentoo AMD64, glibc, multilib 32/64 bits, Portage, systemd, kernel Linux personalizado e modular (scheduler padrão + sched_ext experimental), KDE Plasma estável, Wayland + XWayland, NVIDIA Open Kernel Modules, Vulkan/CUDA/OptiX/NVENC/NVDEC, PipeWire + WirePlumber, Btrfs, systemd-boot, Rust/Python/Bash, Git, Catalyst + scripts próprios, ISO com instalador automatizado, snapshots + kernel alternativo + mídia de recuperação.

Decisão de 03/12/2026: KDE Plasma substitui COSMIC; histórico/estado da migração em `docs/decisoes/2026-12-03-kde-plasma.md`.

## 3. Ambientes de construção e ferramentas

Fluxo: Windows físico (desenvolvimento/orquestração) → WSL2 e Builder VM → Gentoo Custom ISO (sistema + instalador + recuperação) → Testing VM independente → instalação física.

- **WSL2 + Ubuntu:** scripts de construção, Git, aplicações Rust, bibliotecas Python, testes preliminares CUDA/IA, automação de builds, logs e benchmarks. Não é o ambiente principal de validação do SO: kernel e virtualização específicos da Microsoft.
- **Gentoo Builder VM:** Gentoo completo com Portage, GCC/LLVM/Rust, Catalyst (stages e imagens LiveCD/LiveGUI), chroot; compilar kernel e binpkgs, empacotar sistema e gerar ISO inicializável. Compilar em filesystem Linux interno à VM, não em NTFS compartilhado.
- **Gentoo Testing VM:** instalar a ISO em disco vazio, testar UEFI, particionamento, systemd, hardware virtual, Plasma (limitações gráficas), instalação/atualização de pacotes e recuperação; comprovar independência do ambiente de build.
- **Windows:** WSL2 + Ubuntu (desenvolvimento/computação), VMware Workstation (virtualização), VS Code (edição), Git, Windows Terminal (gerenciar ambientes), PowerShell (automação), Rufus ou Ventoy (mídia), HWiNFO (hardware), CapFrameX (jogos), CrystalDiskMark (SSD). Preferir inicialmente VMware pela aceleração gráfica Linux virtual (OpenGL via Mesa, sem acesso direto à RTX); Hyper-V e QEMU como alternativas de compatibilidade.

| VM | vCPU | RAM | Disco expansível | Firmware |
|---|---:|---:|---:|---|
| Builder | 12 de 16 | 22 de 32 GB | 300 GB | UEFI |
| Testing | 8 | 12 GB | 100 GB | UEFI |

Não executar ambas simultaneamente com essas alocações; encerrar WSL2 quando dispensável durante builds pesados. Reserva planejada: Builder 300 GB + Testing 100 GB + ISOs/versões anteriores 80 GB + WSL2/ferramentas 30 GB + benchmarks/auxiliares 40 GB = 550 GB. Discos expansíveis não ocupam necessariamente a capacidade total de imediato; verificar espaço livre real antes de começar.

## 4. Repositório, automação e artefatos

Nome provisório `gentoo-performance`. Registrar todas as alterações manuais e versionar configurações relevantes no Git; excluir binários compilados, ISOs, caches, senhas e chaves privadas do versionamento normal.

Estrutura planejada (listas entre chaves representam entradas distintas):

```text
gentoo-performance/
  README.md, CHANGELOG.md, Makefile
  config/
    hardware/{zen3.conf,b550.conf,blackwell.conf}
    portage/{make.conf,package.use/,package.accept_keywords/,package.env/,repos.conf/}
    kernel/{generic.config,virtual.config,physical.config,experimental.config}
    systemd/, kde/, network/, storage/, performance/
  packages/{base,desktop,gaming,ai,rendering,development}.txt
  overlays/performance-overlay/
  patches/{kernel/,packages/}
  build/{bootstrap,build-rootfs,build-packages,build-kernel,build-stage4,build-iso}.sh
  installer/{disk,filesystem,deploy,bootloader,firstboot}.sh
  catalyst/{catalyst.conf,stage4.spec,livecd.spec}
  apps/{performance-daemon/,plasma-performance-applet/,spotlight/,system-control/}
  tests/{boot/,installer/,desktop/,gaming/,compute/,recovery/}
  benchmarks/, manifests/, docs/, artifacts/
```

Interface própria a implementar (não comandos nativos do Gentoo): `make bootstrap`, `make rootfs`, `make packages`, `make kernel`, `make stage4`, `make iso`, `make test`, `make release`. Meta: reconstrução integral com `make release`.

Usar Catalyst + automação específica de instalação, não clonar disco virtual (evitar transportar configurações da VM). Quatro artefatos:

- `gentoo-zen3-stage4.tar.zst`: sistema completo pré-compilado/configurado, pronto para extração no SSD.
- `binpkgs/`: repositório privado de pacotes Zen 3, reutilizável para reinstalações/alterações sem recompilação.
- `gentoo-performance-amd64.iso`: Live inicializável + instalador + imagem do sistema.
- `gentoo-performance-rescue.iso`: ambiente independente para reparo, snapshots e reinstalação do bootloader.

A instalação extrairá Stage 4, configurará a máquina e instalará o bootloader, sem recompilar Plasma, GCC, Firefox e bibliotecas. ISO: base/bibliotecas compiladas; Portage/USE flags configurados; kernel personalizado compilado e kernel de recuperação incluído; NVIDIA pré-compilado para os kernels correspondentes; Plasma e apps nativas instalados, Plasma/PipeWire/temas/atalhos/perfis configurados; infraestrutura de snapshots; Steam conforme licença; Vulkan instalado; CUDA instalado ou no bundle de IA. Usuário/senha, particionamento, UUIDs e identificadores definidos/gerados na instalação. Modelos de IA em bundle opcional; biblioteca de jogos instalada depois. Separar modelos e jogos da ISO principal para evitar reconstruções enormes.

## 5. Compilação e reprodutibilidade

Compilar uma vez na Builder e reutilizar binpkgs via Portage. Configuração inicial conservadora:

```bash
COMMON_FLAGS="-march=znver3 -O2 -pipe"
CFLAGS="${COMMON_FLAGS}"
CXXFLAGS="${COMMON_FLAGS}"
FCFLAGS="${COMMON_FLAGS}"
FFLAGS="${COMMON_FLAGS}"
RUSTFLAGS="-C target-cpu=znver3"
MAKEOPTS="-j12"
FEATURES="buildpkg"
PKGDIR="/var/cache/binpkgs"
DISTDIR="/var/cache/distfiles"
VIDEO_CARDS="nvidia"
```

Usar `-march=znver3` (suportado pelo GCC), não `native`: o hypervisor pode expor CPU/instruções diferentes do Ryzen físico. Verificar AVX2, FMA e demais instruções na VM para evitar falhas de programas recém-compilados durante build/testes. Perfis virtuais acrescentam Mesa e suporte ao dispositivo gráfico virtual.

Perfis: `generic` (Live/recuperação, ampla compatibilidade); `zen3` (produção); `experimental` (LTO, PGO, BOLT, patches). Experimental não substitui automaticamente produção: exigir ganhos e estabilidade comprovados.

Manifesto por build: commits do projeto e repositório Gentoo; versão estável do Plasma e commits de repositórios adicionais, se usados; versões GCC/LLVM/Rust, kernel/patches, NVIDIA/CUDA; USE flags/opções de compilação; lista completa de pacotes; SHA-256 dos artefatos. Reproduzir a mesma configuração lógica; identidade binária byte a byte é meta adicional, não garantia inicial.

## 6. Roadmap (16 fases, estado inicial: 0/16, 0%)

Cada fase tem objetivo, entregáveis e critérios de aprovação. Não migrar fisicamente antes de aprovar componentes essenciais.

### 00 — Preparação e benchmarks do Windows

Estabelecer referência objetiva: inventário e temperaturas (HWiNFO), RAM/Infinity Fabric (ZenTimings), CPU (Cinebench), GPU (3DMark ou jogos), jogos (CapFrameX), SSD (CrystalDiskMark), IA (llama-bench), renderização (Blender Benchmark), backup em disco externo/armazenamento independente.

Registrar FPS médio, 1%/0,1% lows, frametime, temperaturas, frequências, potência, uso de GPU e memória; verificar BIOS, Resizable BAR, velocidade PCIe negociada, FCLK e saúde do SSD. Aprovação: benchmarks registrados, hardware estável e backup verificável.

### 01 — Laboratório virtual

Instalar WSL2/Ubuntu e hypervisor; criar Builder e Testing com UEFI/discos virtuais; instalar Gentoo oficial na Builder, configurar SSH/Git, testar AVX2/FMA e demais instruções relevantes, criar snapshot inicial. Entrega: Builder funcional e Testing independente (ver seção 3).

### 02 — Gentoo base e Portage

Construir rootfs a partir de Stage 3 oficial AMD64/systemd/glibc/multilib. Configurar perfil/repositórios/flags do Portage, Zen 3 e `CPU_FLAGS_X86` (`cpuid2cpuflags` no hardware físico + informações conhecidas do CPU, sem depender só da VM), português brasileiro/UTF-8, `America/Sao_Paulo`, NetworkManager, systemd, Polkit/firewall/permissões, estrutura de usuários para instalação, limites do journald e política de pacotes estáveis. Aprovação: rootfs funcional, dependências resolvidas e sem serviços desnecessários.

### 03 — Compilação e binpkgs

Ordem: (1) GCC/binutils/glibc/LLVM/Rust; (2) systemd/Coreutils/Bash/bibliotecas; (3) Mesa/DRM/Wayland/Vulkan; (4) PipeWire/FFmpeg; (5) Plasma estável/dependências; (6) jogos/IA/navegação/produtividade. Começar com opções conservadoras e controlar versões/dependências. Exemplos a incorporar aos scripts:

```bash
emerge --pretend --verbose --update --deep --newuse @world
emerge --ask --update --deep --newuse @world
emerge --ask --emptytree @world
```

`--emptytree` recompila a árvore de dependências do conjunto selecionado: usar somente em builds controlados. Entrega: repositório privado de binpkgs otimizados + manifesto.

### 04 — Engenharia do kernel

Variantes: K0 Recovery (abrangente, instalação/recuperação); K1 Virtual (VMware/VirtIO/Hyper-V); K2 Zen 3 (produção física); K3 Experimental (patches, sched_ext, ajustes avançados). Basear K2 no inventário físico e em configuração Gentoo funcional; não gerar diretamente com `make localmodconfig` na VM, pois selecionaria módulos do hardware virtual em vez da MSI B550M PRO-VDH.

Avaliar Zen 3/SMT/AMD P-State; Dynamic Preemption; timer 250 vs 1000 Hz; EEVDF/sched_ext; THP/Huge Pages/PSI; io_uring/NVMe multiqueue; MSI/MSI-X/gerenciamento PCI; KVM AMD/IOMMU; mitigações/seccomp/namespaces; perf/eBPF/tracing seletivo. Manter drivers gráficos virtuais no K1 e físicos necessários no K2; compilar módulos NVIDIA separadamente por kernel aplicável e gerar initramfs compatíveis (microcódigo AMD, armazenamento, recuperação). Aprovação: kernels compilados sem erros, boot virtual funcional, kernel físico empacotado com módulos correspondentes.

### 05 — Drivers e aceleração gráfica

Preparar driver NVIDIA compatível com Blackwell e Open Kernel Modules; CUDA SM 12.0; Vulkan loader/bibliotecas NVIDIA; OpenGL GLVND; Wayland DRM KMS/sincronização explícita; XWayland para jogos/apps; bibliotecas gráficas 32/64 bits; NVENC/NVDEC; Mesa virtual/fallback. Builder pode compilar/empacotar módulos sem acesso direto à RTX; carregamento e validação reais só no hardware físico.

### 06 — KDE Plasma Desktop

Usar a versão mais recente marcada estável para AMD64 no snapshot Gentoo fixado para cada build (snapshot atual: Plasma 6.7.6 estável). Atualizar snapshot apenas por decisão explícita registrada no manifesto; não habilitar keywords de teste globalmente para obter versão mais nova.

Sessão padrão Wayland + XWayland; configurar KWin, painel/launcher, SDDM, Dolphin, Konsole, Configurações do Sistema, notificações e workspaces. Manter seleção de componentes/USE flags enxuta e registrada; adaptar experiência ao macOS, aplicar defaults a novos usuários sem depender da home da Builder. Definir integração gráfica Rust conforme necessidade, interfaces KDE/D-Bus quando aplicável. Aprovação: Plasma inicia na Testing VM, navegação, atalhos, notificações, apps e sessão funcionam; NVIDIA validada fisicamente.

### 07 — Gaming Stack

ProtonUp-Qt ou equivalente (versões alternativas), DXVK (DirectX → Vulkan), VKD3D-Proton (DX12), Gamescope (sessões de jogos), GameMode (desempenho), MangoHud (FPS/frametime), Lutris (outras plataformas), SDL (multimídia), gamepads/udev (controles).

Criar matriz de compatibilidade dos jogos usados; testar Vulkan nativo, DirectX/DXVK/VKD3D, DLSS, ray tracing, NVIDIA Reflex, VRR se suportado, shader cache, áudio/microfone, controles e anticheat. VM valida instalação, dependências e abertura de apps, não FPS comparativo com Windows.

### 08 — IA local

Aproveitar 16 GB VRAM da RTX 5060 Ti Blackwell/SM 12.0: CUDA, cuBLAS, cuDNN, TensorRT; PyTorch (computação), assistente/automações/apps integradas ao Plasma. WSL2 permite CUDA real via driver NVIDIA do Windows; não instalar driver gráfico Linux convencional dentro do WSL2 (orientação NVIDIA).

Testes preliminares:

```bash
nvidia-smi
```

```python
import torch
print(torch.cuda.is_available())
print(torch.cuda.get_device_name(0))
print(torch.cuda.get_device_capability(0))
```

Usar ambientes Python isolados e arquivos de dependências versionados para não interferir no SO. Aprovação: CUDA funcional no WSL2, ambientes reproduzíveis e stack preparada no Gentoo.

### 09 — Navegação e renderização

Firefox: PGO/LTO conforme suporte do pacote; FFmpeg: SIMD/NVENC/NVDEC/CUDA; Blender: CUDA/OptiX; mpv: reprodução acelerada; OBS Studio: captura/codificação GPU. Confirmar uso efetivo da GPU por aplicação, não apenas disponibilidade da aceleração.

### 10 — Armazenamento e segurança

Proposta Linux exclusivo após migração completa no Fanxiang S660 2 TB: EFI 2 GiB + Btrfs no restante, com subvolumes sem tamanhos fixos, compartilhando capacidade:

- `@root` SO; `@home` arquivos pessoais; `@games` Steam/jogos; `@ai` modelos; `@render` projetos de vídeo; `@cache` caches/temporários; `@snapshots` snapshots; `@swap` swapfile Btrfs (sem compressão/CoW e demais requisitos).

Em dual boot, preservar partições Windows. Implementar Snapper ou equivalente, backups externos (snapshots não os substituem), TRIM periódico, monitoramento SMART/NVMe, firewall, opção LUKS2.

### 11 — Experiência inspirada no macOS

Priorizar produtividade integrada, não apenas aparência. Reutilizar funcionalidades do Plasma; desenvolver componentes próprios somente se não houver solução adequada.

| Prioridade | Recurso macOS → implementação |
|---|---|
| Alta | Dock → painel Plasma como dock; barra superior → painel Plasma; Spotlight → launcher + indexador próprio; Mission Control → visão geral/workspaces Plasma; Finder → Dolphin; Quick Look → preview integrado/extensões; Spaces → workspaces; Control Center → applet próprio; Time Machine → Btrfs + Restic; Keychain → Secret Service |
| Média | AirDrop → LocalSend; FileVault → LUKS2; Automator → motor próprio; Activity Monitor → monitor Rust; Stage Manager → gerenciamento de janelas KWin |
| Baixa | Universal Clipboard → integração própria ou KDE Connect |
| Experimental | Apple Intelligence → assistente IA local |

Aplicações próprias em Rust, empacotadas no overlay para instalação/atualização/remoção pelo Portage:

- **Spotlight Engine:** busca de arquivos, apps, documentos, cálculos, comandos e IA local; Tantivy, SQLite, Plasma.
- **System Control Center:** áudio, rede, monitores, desempenho, GPU e serviços; D-Bus, Plasma.
- **System Monitor:** CPU, GPU, RAM, VRAM, SSD, temperaturas e processos; NVML, sysfs, Plasma.
- **Automation Engine:** automações locais, gatilhos, atalhos e tarefas; Tokio, systemd, D-Bus.
- **Local Intelligence:** assistente desktop com modelos executados na RTX 5060 Ti; llama.cpp, CUDA, Plasma.

### 12 — Gerenciador de desempenho em Rust

`Performance Engine` (nome provisório): serviço central que adapta recursos à atividade via interfaces kernel, systemd, cgroups, D-Bus e NVIDIA; pode detectar jogos/cargas IA e sugerir mudança de perfil. Perfis: Gaming, AI Compute, Desktop, Rendering. Protótipo Gaming: CPU baixa latência, GPU prioriza gráficos, scheduler Gaming se validado, descarregar modelos IA ociosos, armazenamento prioriza tarefas interativas, pausar indexação; maximizar estabilidade de FPS e reduzir frametime. Protótipo apenas conceitual, sem alterar desempenho real. Não criar scheduler do zero inicialmente; usar mecanismos existentes e medir resultados.

### 13 — Stage 4, instalador e ISO

Instalador inicialmente Bash, com validação rigorosa; GUI integrada ao KDE opcional posteriormente, tecnologia a definir. Artefatos e conteúdo conforme seção 4.

Fluxo obrigatório, em ordem:

1. Boot pelo pendrive (UEFI + Live).
2. Detectar CPU, GPU, memória, NVMe e rede.
3. Selecionar disco e modo (limpo, dual boot ou recuperação).
4. Definir usuário, senha, hostname e criptografia.
5. Mostrar partições afetadas e confirmar operações no disco.
6. Extrair Stage 4.
7. Configurar fstab, UUIDs, initramfs e serviços da máquina.
8. Instalar systemd-boot e entradas de recuperação.
9. Verificar integridade, permissões e arquivos essenciais.
10. Reiniciar e realizar primeiro login no Plasma.

Segurança obrigatória: validar identidade/capacidade do disco, partições existentes, presença do Windows, mostrar operações destrutivas, confirmar explicitamente antes de qualquer formatação, verificar integridade do Stage 4 e registrar logs. Não incluir senhas, identificadores (inclusive `machine-id`, conforme systemd) ou chaves SSH privadas da Builder.

Edições (tamanhos iniciais estimados, dependentes de pacotes/compressão):

- **Performance Core (4–8 GB):** base, Plasma, drivers, ferramentas essenciais, kernel.
- **Performance Full (10–25 GB):** Core + jogos, IA, renderização, desenvolvimento; principal imagem de migração, instalação básica offline. Logins, jogos, modelos e componentes com restrições de distribuição podem exigir internet posteriormente.
- **Performance Recovery (1–2 GB):** kernel abrangente e ferramentas de recuperação.

Usar mídia que suporte arquivos >4 GB, evitando o limite do FAT32 para a ISO completa.

### 14 — Quality Assurance (antes de substituir Windows)

Buscar falhas antes da migração. Matriz indica capacidade de validação, não testes já realizados:

| Ambiente | Validação | Testes |
|---|---|---|
| Builder VM | Completa | Compilação do sistema/kernel, resolução de dependências, geração Stage 4/ISO |
| Testing VM | Completa | Boot ISO UEFI, instalação em disco vazio/offline, boot Gentoo, atualizações Portage, snapshots Btrfs, recuperação do boot |
| Testing VM | Parcial | Inicialização Plasma, atalhos e funcionalidades |
| WSL2/VM | Completa | Testes unitários Rust |
| WSL2 | Parcial | CUDA na RTX 5060 Ti |
| Hardware físico | Pendente | NVIDIA nativo, FPS jogos, latência kernel, Resizable BAR, monitor 144 Hz/VRR, temperaturas/boost |

Limitação: VM convencional no Windows não valida plenamente NVIDIA nativo; Microsoft não oferece suporte oficial a passthrough DDA/GPU-P convencional em Windows cliente/hardware desktop alvo. Não depender de passthrough experimental da única RTX. CUDA computacional em WSL2 não substitui testes físicos de driver NVIDIA, Wayland, Vulkan e desempenho de jogos. Validação de drivers nativos, ajuste final do kernel, compatibilidade real de jogos e otimização efetiva de CPU/GPU dependem do Gentoo físico.

### 15 — Bare Metal e migração

Não apagar Windows imediatamente. Sequência: (1) backup externo de arquivos/chaves; (2) gerar/verificar ISO; (3) criar pendrive bootável; (4) boot físico pelo pendrive; (5) verificar CPU/GPU/rede/SSD/periféricos; (6) validar boot/NVIDIA em Live apropriada; (7) instalar primeiro em partição separada ou SSD secundário; (8) testar Gentoo físico; (9) comparar desempenho com Windows; (10) migrar arquivos/apps; (11) remover Windows somente após aprovação.

Se houver BitLocker/criptografia de dispositivo, salvar chave de recuperação e verificar estado antes de modificar partições/UEFI. Verificar Secure Boot: assinatura própria de kernels/módulos NVIDIA ou desativação temporária para testes mediante decisão explícita.

## 7. Releases

| Versão | Nome | Escopo |
|---|---|---|
| v0.1 | Foundation | Base, Portage, Zen 3, ambiente de compilação |
| v0.2 | Kernel | Kernels virtual, físico e recuperação |
| v0.3 | Desktop | Plasma, Wayland, áudio, rede, apps essenciais |
| v0.4 | Gaming | Steam, Proton, Vulkan, ferramentas de desempenho |
| v0.5 | Compute | CUDA, PyTorch, llama.cpp, renderização |
| v0.6 | Installer | Stage 4, instalador automatizado, primeira ISO |
| v0.7 | Native Experience | Recursos macOS e apps próprias |
| v0.8 | Performance Engine | Perfis dinâmicos e integração Plasma |
| v0.9 | Release Candidate | Instalação, recuperação, validação virtual |
| v1.0 | Production | Instalação física, benchmarks, aprovação do hardware real |

Não exigir todas as apps próprias para a primeira versão utilizável; experiência macOS pode evoluir após migração.

## 8. Metodologia de desempenho

Comparar A: Windows atual (original); B: Gentoo padrão (sem otimizações agressivas); C: Gentoo Zen 3 (compilação/kernel personalizados); D: Gentoo Experimental (PGO/LTO/sched_ext/ajustes). CachyOS como referência externa opcional para evitar otimizações não competitivas.

Gentoo Performance Index (calculadora ponderada para futuros benchmarks): referência = 100; exemplo inicial Gentoo = 100,00, diferença 0,00% (valores ilustrativos, não medições; permitir redefinir valores).

| Métrica | Unidade/indicador | Peso inicial proposto |
|---|---|---:|
| Jogos | FPS médio e estabilidade de frametime | 30% |
| IA local | tokens/s | 25% |
| Responsividade/navegação | pontuação | 15% |
| Renderização de vídeo | segundos | 10% |
| Computação geral | pontuação | 10% |
| Estabilidade | pontuação | 5% |
| Armazenamento | MB/s | 5% |

Estabilidade mínima obrigatória independentemente do índice. Avaliar cada otimização isoladamente; descartar scheduler, flag ou ajuste de kernel que piore resultados. Não presumir ganhos por adoção em outra distribuição de desempenho.

Esforço estimado por área (distribuição, não duração): ambiente/base 10%; kernel/otimizações 15%; Plasma/gráficos 15%; gaming/IA/multimídia 15%; apps Rust 20%; instalador/ISO 10%; testes/validação física 15%.

## 9. Aprovação v1.0 (estado inicial: 0/20)

Sistema concluído somente após cumprir os 20 requisitos:

- Construção: [ ] compilado para Zen 3; [ ] binpkgs próprios; [ ] configurações versionadas; [ ] pipeline automatizado.
- Instalação: [ ] ISO UEFI; [ ] instalação básica offline; [ ] instalador validado em disco virtual vazio; [ ] kernel alternativo e recuperação.
- Desktop: [ ] Plasma funcional; [ ] Wayland/NVIDIA funcionais; [ ] áudio/periféricos funcionais; [ ] monitor 144 Hz.
- Desempenho: [ ] Steam/Proton funcionais; [ ] CUDA nativo funcional; [ ] renderização acelerada; [ ] benchmarks comparativos registrados.
- Confiabilidade: [ ] atualizações testadas; [ ] snapshots/recuperação testados; [ ] segurança preservada; [ ] estabilidade comprovada no hardware físico.

## 10. Referências técnicas

Priorizar documentação oficial e repositórios dos projetos:

- [Gentoo Handbook AMD64](https://wiki.gentoo.org/wiki/Handbook:AMD64), [Portage Binary Package Guide](https://wiki.gentoo.org/wiki/Binary_package_guide), [Catalyst](https://github.com/gentoo/catalyst).
- [KDE Plasma](https://kde.org/plasma-desktop/), [Plasma no Gentoo](https://packages.gentoo.org/packages/kde-plasma/plasma-meta).
- [Linux Kernel](https://docs.kernel.org/), [sched_ext](https://docs.kernel.org/scheduler/sched-ext.html), [GCC](https://gcc.gnu.org/).
- [NVIDIA CUDA](https://docs.nvidia.com/cuda/), [CUDA WSL Guide](https://docs.nvidia.com/cuda/wsl-user-guide/).
- [Valve Proton](https://github.com/ValveSoftware/Proton), [llama.cpp](https://github.com/ggml-org/llama.cpp), [Btrfs](https://btrfs.readthedocs.io/).
- Outras fontes citadas: Gentoo wiki (stages, Catalyst e binpkgs; espelho `emirror.d0a.io`), `austriancoder.pages.freedesktop.org` (gráficos virtuais VMware/Mesa), Freedesktop (machine-id), Microsoft Learn (limitações DDA/GPU-P); referência CUDA on WSL 13.5.

## 11. Primeira etapa prática

Preparar Windows e inventariar hardware sem alterações destrutivas. Executar no PowerShell como administrador:

```powershell
# Windows
Get-ComputerInfo | Select-Object WindowsProductName, WindowsVersion, OsBuildNumber, OsArchitecture
# BIOS
Get-CimInstance Win32_BIOS | Select-Object Manufacturer, SMBIOSBIOSVersion, ReleaseDate
# Placa-mãe
Get-CimInstance Win32_BaseBoard | Select-Object Manufacturer, Product, Version
# RAM
Get-CimInstance Win32_PhysicalMemory | Select-Object Manufacturer, PartNumber, Capacity, Speed, ConfiguredClockSpeed, DeviceLocator
# Armazenamento
Get-PhysicalDisk | Select-Object FriendlyName, MediaType, BusType, Size, HealthStatus
Get-Volume | Select-Object DriveLetter, FileSystem, Size, SizeRemaining
# GPU/driver
nvidia-smi
# Virtualização
Get-CimInstance Win32_Processor | Select-Object Name, NumberOfCores, NumberOfLogicalProcessors, VirtualizationFirmwareEnabled, SecondLevelAddressTranslationExtensions
# WSL
wsl --status
wsl --list --verbose
```

São comandos diagnósticos; ausência de WSL ou `nvidia-smi` não impede preparação posterior. Últimos dados essenciais para definir o laboratório: versão Windows, espaço livre SSD, BIOS e suporte à virtualização.
