# PrataOS Personal Performance

Gentoo AMD64 multilib para a workstation Ryzen 7 5700X e RTX 5060 Ti. A receita usa o GNOME Minimal da linha `gnome-calamares` e constrói em árvores isoladas no próprio Gentoo. O RUN de 09–10/12/2026 adotou binários oficiais genéricos com compilação residual nas mídias, preservando a compilação personalizada do target. A automação versionada ainda prevê reconstrução integral; consulte o diário antes de retomar. A Live usa K0 e Calamares. O destino recebe K0 e K3, Btrfs e GRUB em ESP dedicada.

`make check` roda os testes locais sem formatar discos. `make inventory OUT=/caminho/novo` registra a coleta em um diretório privado. O inventário inclui identificadores de dispositivos e deve ficar fora do Git.

## Padrões da instalação

Português do Brasil (`pt_BR.UTF-8`) é o idioma inicial do Calamares, do GNOME e do sistema. O seletor de idioma continua disponível durante a instalação. O dicionário pt-BR do Hunspell fica disponível para os aplicativos GNOME compatíveis e é a preferência inicial no Firefox e no Thunderbird.

O teclado Estados Unidos (Internacional) usa teclas mortas. Apóstrofo seguido de `c` ou `C` dá `ç` ou `Ç`. O Calamares permite trocar o layout durante a instalação e o GNOME permite ajustá-lo depois. O mouse usa o perfil plano por padrão, com sensibilidade ajustável nas Configurações.

O destino inclui htop, Gentoolkit, o comando `tree`, os portais XDG do GNOME e GTK, Loupe, File Roller, Thunderbird, VLC, Decibels e Bitwarden Desktop, além do BlueZ com `bluetooth.service` habilitado. Portage e Flatpak ficam disponíveis para gerenciar aplicativos. O build físico compila Firefox com Clang, Wayland e as flags Zen 3 do perfil. A aceleração gráfica segue a detecção do Firefox. PGO e LTO ficam para ensaios separados.

O Decibels 49.6.1 é empacotado pelo overlay local `prata-desktop`. A receita e o patch TypeScript vêm do ebuild GURU 49.6.1-r1. O Manifest fixa o código-fonte oficial e o pacote é incluído no Stage 4 para instalação offline. [GNOME Decibels](https://gitlab.gnome.org/GNOME/decibels) · [Receita GURU](https://gitweb.gentoo.org/repo/proj/guru.git/tree/media-sound/decibels)

## Build físico

Execute em sessão Gentoo nativa com um checkout limpo do commit a construir. O diretório de trabalho deve ser Btrfs, pertencer a root e ter modo 0700. Reserve pelo menos 180 GiB livres para iniciar, incluindo 40 GiB de margem. Os logs e insumos ficam em `BUILD_ROOT/runs/<RUN>`.

| Variável | Insumo |
| --- | --- |
| `COMMIT` | SHA completo do checkout |
| `BUILD_ROOT` | Diretório Linux dedicado ao build |
| `STAGE3` e `GENTOO_KEYRING` | Stage 3 AMD64 systemd/glibc multilib oficial, seu arquivo adjacente `.asc` e keyring público Gentoo |
| `GENTOO_REPO` | Árvore Gentoo autenticada previamente, no commit oficial do lock do projeto |
| `KERNEL_ARCHIVES` | Diretório com os três arquivos K0/K1/K2 publicados |
| `RELEASE_KEY`, `RELEASE_KEYRING`, `RELEASE_GNUPGHOME` | Fingerprint e chave pública única para verificar a release, mais diretório externo de assinatura |
| `NVIDIA_LICENSE` | `none` por padrão. Use `private` somente após autorização de instalação local e inclusão na mídia privada |
| `K3_EXPERIMENT` | `baseline` por padrão. `hz1000`, `preempt` e `generic` geram variantes de ensaio |

Instale no host as ferramentas indicadas pelo preflight, incluindo Catalyst, squashfs-tools, pahole e GRUB com BIOS/UEFI. O ambiente que executa o build precisa do namespace de montagem e de acesso ao agente de assinatura.

```bash
make preflight
make release
```

`make release` inicia uma execução nova e roda preflight, rootfs, packages, kernel, Stage 4, ISO e verificações estáticas. Para inspecionar saída entre fases, inicie com `make preflight`, guarde o valor de `RUN` e execute `make rootfs packages kernel stage4 iso test RUN=<RUN>` sem paralelismo. `make release RUN=<RUN>` continua uma execução que já passou pelo preflight. O build conserva logs de falhas e insumos usados. Cada release candidata inclui Stage 4, índice e binpkgs, K3, mídia Live, mídia de recuperação, hashes e assinatura. `make promote` exige `QA_REPORT` e sua assinatura vinculadas ao candidato. Siga o roteiro de homologação antes de promover ou autorizar gravação em disco físico. [QA e recuperação](docs/workstation/qa.md)

## Estado

A workstation roda a RC1 GNOME com K0/Nouveau. Em 10/12/2026, target (950/950) e Live (850/850) concluíram; Recovery está em construção, sem confirmação de término. Replay, K3 oficial, Stage 4, ISOs e QA permanecem pendentes. [Diário e retomada do RUN](docs/workstation/build-2026-12-09-10.md) · [Plano rEFInd pós-instalação](docs/workstation/dual-boot-refind.md). [Arquitetura e inventário](ARCHITECTURE.md) · [Roadmap e retomada para outra LLM](ROADMAP.md) · [Proveniência](docs/workstation/proveniencia.md)

## UEFI Secure Boot

Use `SECURE_BOOT=signed` para produzir Live e Recovery UEFI e instalar rEFInd com UKIs assinadas. A documentação cobre os insumos, as atualizações, a preservação da confiança Windows e a homologação. [Secure Boot](docs/workstation/secure-boot.md)
