# Arquitetura do PrataOS Personal Performance

Este documento descreve a workstation física e a trilha `personal-performance`. A workstation usa Windows 11. Os inventários da instalação Gentoo são históricos. [Construção a partir do zero](docs/construir-live.md) · [Critérios de aceite](ROADMAP.md)

## Linhas do projeto e instalação em uso

| Referência | Papel |
| --- | --- |
| `cac8fb8` (histórico de master) | Linha histórica KDE Plasma com instalador próprio Qt/QML e Engine Rust. Consulte a arquitetura dessa revisão para manter esses componentes. |
| `gnome-calamares` / `38b88fa` | RC1 GNOME Minimal e receitas históricas da Builder. É a base Git da trilha física. |
| `PrataOS-GNOME-K0-test-r2.iso` | Primeira candidata GNOME usada pelo operador para instalar o sistema que roda na workstation. K0 e Nouveau são a referência física de desempenho. |
| `personal-performance` | Receita para reconstrução do Gentoo, Stage 4, Live e Recovery. A master recebeu a receita GNOME em `9d455e6`. [Guia de construção](docs/construir-live.md) · [Diário do RUN recuperado](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/build-2026-12-09-10.md) |

Desenvolvimento, compilação e testes de desempenho usam o Gentoo físico ao lado do Windows. A Builder VMware e o WSL2 documentados nas revisões anteriores são fontes de evidência histórica. O equipamento instalado é também o controle do experimento. Use árvores descartáveis e insumos isolados para compilar e preserve a instalação de referência para benchmarks e recuperação. [Proveniência dos artefatos históricos](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/proveniencia.md)

## Workstation física

Inventário de referência de 09/12/2026. As observações pontuais precisam ser repetidas antes de tomar decisões sobre firmware, desempenho ou discos.

| Componente | Configuração observada ou informada | Confirmação pendente |
| --- | --- | --- |
| CPU | AMD Ryzen 7 5700X Vermeer/Zen 3, 8 núcleos e 16 threads SMT, um nó NUMA, L2 de 4 MiB e L3 de 32 MiB. Microcódigo `0xa201213`. AVX2, FMA, BMI1/2, AES, SHA e AMD-V observados. | Registrar saída completa de `cpuid2cpuflags`, CPPC Preferred Cores, clocks sustentados e estabilidade. |
| Placa-mãe e firmware | MSI B550M PRO-VDH WIFI `MS-7C95` v1.0. BIOS AMI `2.P2` de 25/08/2026. IOMMU AMD e remapeamento observados no inventário anterior. | AGESA, Above 4G, ReBAR, PBO e CO antes de ensaiar alterações de desempenho. |
| Memória e refrigeração | 32 GB DDR4 em quatro módulos e water cooler de 240 mm, conforme especificação do operador. O Linux expôs cerca de 31 GiB. Nenhum swap observado no inventário original; swap temporária de 32 GiB ativada durante o build após OOM. | Confirmar módulos, canais, DDR4-3200 CL16 e FCLK/UCLK/MCLK efetivos. Registrar temperaturas sob carga com as mesmas condições de comparação. |
| GPU e monitor | GeForce RTX 5060 Ti Blackwell, PCI `10de:2d04`, 16 GB nominais e capacidade CUDA SM 12.0. A sessão usa Nouveau. Monitor LG UltraGear ligado por DP, com 144 Hz anunciado no inventário EDID anterior. | NVIDIA Open Kernel Modules, VRAM utilizável, ReBAR, PCIe sob carga, modo ativo, resolução nativa, 144 Hz e VRR. |
| Redes | Realtek RTL8111/8168, Intel Wireless-AC 3168 e Bluetooth Intel USB observados. | Firmware efetivo, pareamento, suspensão e reconexão. |
| Áudio e periféricos | HDA AMD/Realtek ALC897, HDMI NVIDIA, USB xHCI, periféricos Razer e Mystic Light registrados. | Analógico, microfone, HDMI, armazenamento USB e Xbox por USB/BT com o modelo real. |
| Armazenamento | Fanxiang S660 2 TB, Kingston NV2 500 GB e Toshiba MQ01ABD100 de 1 TB por USB. No inventário anterior, o Fanxiang negociou PCIe 4.0 ×4 e o Kingston 3.0 ×4. | SMART, throughput e estabilidade sob carga. |

A matriz histórica do K3 registra IDs, Kconfig, dependências e firmware para a verificação física. [Matriz do K3](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/k3.md)

### Dual boot e armazenamento em uso

| Disco ou partição | Papel observado |
| --- | --- |
| Fanxiang S660 | Partição NTFS Jogos de cerca de 1,6 TiB e área Gentoo separada. O Btrfs Gentoo tem cerca de 243 GiB. A numeração observada foi `nvme0n1p2` para Jogos, `nvme0n1p3` para Btrfs e `nvme0n1p4` para a ESP Gentoo de 1 GiB. |
| Kingston NV2 | Windows, sua ESP dedicada de 200 MiB, MSR e partição de recuperação. |
| Toshiba USB | Mídia externa com NTFS. Seu uso como destino de backup depende de autorização e espaço verificado. |

O boot Gentoo registrado no inventário histórico usava GRUB na ESP do Fanxiang, e a entrada Windows usava a ESP do Kingston. A receita UEFI atual usa rEFInd e uma ESP dedicada ao PrataOS. A homologação de dual boot fica para uma rodada futura. Systemd-boot é um ensaio opcional com arquivos BLS separados. [Plano histórico de dual boot](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/dual-boot-refind.md) · [Construção UEFI atual](docs/construir-live.md) · [Script do ensaio systemd-boot](build/stage-systemd-boot.sh)

Os subvolumes do Gentoo em uso são `@`, `@home`, `@cache` e `@log`. Btrfs usa compressão `zstd:1` e discard assíncrono. Ambos os NVMe usam scheduler `none`. Os nomes Linux dos dispositivos são observações, pois podem mudar a cada boot. Confirme o disco por identidade, tamanho e PARTUUID antes de qualquer gravação. Preserve Windows, Jogos e as ESPs em uso durante o build e QA. A futura instalação limpa depende de backup externo, inventário atualizado e autorização do plano concreto. O Btrfs e a ESP existentes têm filesystems e são rejeitados pelo modo de partições preparadas enquanto estiverem nesse estado. A reinstalação física exige um plano de armazenamento e backup aprovado à parte.

### Estado do software instalado

- Gentoo AMD64 glibc/multilib, Portage e systemd. Perfil instalado `default/linux/amd64/23.0/desktop/gnome/systemd`. Snapshot Gentoo fixado em `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`. O cache binário local é parcial. [Lock Gentoo](manifests/gentoo-repository.lock)
- GNOME Shell 50.6, GDM 50.3-r2, systemd 261.2, PipeWire 1.6.9, WirePlumber 0.5.18 e BlueZ 5.87 observados no banco local do Portage. Diagnósticos de Bluetooth, PipeWire, Keyring e TPM exigem sessão nativa e evidência de reprodução.
- K0 `6.18.65-gentoo-dist-bin` é o único kernel localizado em `/boot`. Usa 300 Hz e preempção dinâmica com `PREEMPT_LAZY`. O suporte a sched_ext existe no kernel, com estado desativado. AMD P-State usa modo `active`, driver `amd-pstate-epp`, governor `powersave` e EPP `balance_performance`.
- O Portage instalado usa `-O2 -pipe`, `MAKEOPTS=-j12` no inventário inicial (posteriormente `-j14` confirmado), `FEATURES=buildpkg` e `VIDEO_CARDS="vmware lavapipe"`. A RTX está vinculada ao Nouveau. O target Zen 3 foi compilado em árvore isolada; a auditoria NVIDIA/K3 experimental não representa homologação física.

## Construção do Personal Performance

O alvo é uma ISO Gentoo pré-compilada com instalação offline. Prioridades de uso do operador, em ordem, são jogos, IA local, navegação e renderização. A liberação depende de estabilidade e de medições no hardware físico.

```mermaid
flowchart LR
    A[Commit limpo e insumos verificados] --> B[Preflight e lock]
    B --> C[Rootfs target, live, replay e recovery]
    C --> D[Portage, toolchain e replay GPKG sem rede]
    D --> E[K0 verificado e K3 compilado em staging]
    E --> F[Stage 4 e SquashFS assinada]
    F --> G[ISO Live Calamares e ISO Recovery]
    G --> H[Checks estáticos e candidato]
    H --> I[QA no hardware e promoção assinada]
```

- `Makefile` chama [personal-build.sh](build/personal-build.sh). O fluxo exige commit completo, checkout limpo, área Btrfs dedicada com root e modo 0700, inicialização com 180 GiB livres e margem de 40 GiB entre fases. O lock é exclusivo por `BUILD_ROOT`. Cada execução tem diretórios de insumos, logs, saída e marcadores de fase.
- [Preflight](build/personal-preflight.sh) verifica Stage 3 oficial assinado, identidade de sua chave, snapshot Gentoo, arquivos K0/K1/K2, ferramentas, recursos e insumos de assinatura. O snapshot local precisa ter origem autenticada antes de ser fornecido ao build. A receita registra hashes dos insumos, sem substituir a autenticação da origem. Segredos, chaves privadas e inventário com identificadores ficam fora do Git.
- [Rootfs](build/personal-rootfs.sh) parte de Stage 3 em quatro árvores distintas. Os chroots usam namespaces de montagem/PID, `/dev` mínimo, `/proc` e sysfs somente leitura, `/run` separado e seleção de rede por fase. Portage e ebuilds executam com o limite de capacidades descrito em [personal-chroot.sh](build/personal-chroot.sh). A receita depende de entradas confiáveis.
- **Target/replay** usam `-march=znver3 -O2 -pipe` e `RUSTFLAGS=-C target-cpu=znver3`, com exceções de toolchain em `package.env`. A receita importa bundles assinados por árvore quando fornecidos, registra o plano residual aprovado, testa executáveis 32/64 bits e compara o Replay com o Target por instância GPKG. **Live/recovery** usam flags genéricas e nunca recebem seeds Zen 3 do Target. O cache Zen 3 não integra as mídias. O perfil gráfico efetivo das mídias é `vmware lavapipe nouveau`; aceleração em outras GPUs requer QA. [Portage e overlays](config/README.md)
- **K0** é a distribuição e recuperação. **K1** é o artefato VMware preservado. **K2** é o controle físico conservador. **K3** é o candidato Personal Performance com ID de kernel exclusivo, diff em relação a K0/K2 e conferência pós-`olddefconfig`. A baseline K3 mantém 300 Hz, preempção lazy e EEVDF. `hz1000` e `preempt` são fragmentos separados e ainda precisam de compilação e teste. LAVD e ThinLTO do kernel continuam pendentes. [Kconfig da referência](manifests/live-uefi-20261213/k3.config) · [Matriz histórica de hardware](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/k3.md)
- O perfil privado NVIDIA corrente seleciona o userspace 620.85.02 e compila módulos open contra a árvore K3 correspondente. A aceitação da licença precisa ser registrada pelo operador antes de incluir o conjunto privado. K0/Nouveau é a recuperação da receita atual. K0/NVIDIA e K2/NVIDIA são comparações físicas pendentes.
- `build/build-stage4.sh` gera Stage 4 em tar Zstd e a imagem alvo SquashFS. `build/build-media.sh` embute a imagem alvo assinada na Live e usa K0, Dracut, SquashFS, GRUB e o helper Catalyst para gerar as imagens Live e Recovery no modo legado. No modo assinado, embute as UKIs assinadas e usa dm-verity para autenticar as mídias. `make test` verifica artefatos e catálogos, arquivos e pacotes esperados, hashes e entradas BIOS/UEFI. Após essa etapa, `make release` move a saída para `BUILD_ROOT/candidates/<RUN>`. `make promote` exige relatório de QA assinado, a baseline K3, o perfil NVIDIA privado e hashes correspondentes. [Critérios históricos de QA](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/qa.md)

## Instalação e experiência de fábrica

A receita Live usa Calamares `3.4.2-r2::prata-desktop`. O módulo nativo `partition` e KPMcore são responsáveis pelas gravações. O instalador autentica o payload antes de executar o plano GPT. O particionamento exige ESP dedicada FAT32 de 1 GiB e raiz Btrfs de pelo menos 28 GiB. Os módulos nativos montam a árvore Btrfs, extraem o Stage 4 e configuram a identidade e o fstab. O job final confere os arquivos na ESP dedicada e configura K0 como padrão no caminho UEFI da ESP. [Resumo da homologação](docs/construir-live.md#homologação)

O padrão é português do Brasil (`pt_BR.UTF-8`) no sistema, Calamares e GNOME, com `America/Sao_Paulo`. O teclado Estados Unidos Internacional usa `us+intl` e Compose para apóstrofo seguido de `c` ou `C`. O dicionário do sistema é `app-dicts/myspell-pt-br`, com preferência inicial pt-BR no Firefox e Thunderbird. A receita habilita BlueZ e inclui htop, Gentoolkit, Loupe, File Roller, Thunderbird, VLC, Decibels, Bitwarden Desktop, Firefox compilado com Clang e portais XDG GNOME/GTK. [Composição do destino](packages/gnome-physical.txt) · [Padrões versionados](config/README.md)

O Gaming Mode inicial oferece scopes de usuário e leases reversíveis, com Feral GameMode e inibição de suspensão opcionais. Ajustes privilegiados, LAVD e ganho de desempenho continuam pendentes de medição. [Protocolo de benchmarks](benchmarks/README.md)

A Live reempacotada conserva o dm-verity e autentica o Target com a assinatura GPG do manifesto. [Procedimento de reempacotamento da candidata testada](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/recuperar-ambiente.md#live-uefi-para-homologação-da-instalação)

O guia atual orienta a construção a partir de fontes públicas. O procedimento histórico registra os pontos de retomada e a fixação dos insumos recuperados. [Construção do zero](docs/construir-live.md) · [Reprodutibilidade do RUN histórico](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/reprodutibilidade.md)
