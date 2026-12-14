# PrataOS Personal Performance

Gentoo AMD64 multilib para a workstation Ryzen 7 5700X e RTX 5060 Ti. O Target e o Replay usam Zen 3, e as mídias mantêm o perfil genérico. A prioridade atual é instalar pelo Calamares em modo UEFI com Secure Boot desativado e validar a primeira inicialização. [Instalador](docs/workstation/instalador-live.md)

Para retomar a partir do Windows, use o [procedimento de recuperação dos insumos](docs/workstation/recuperar-ambiente.md). Confira as evidências exigidas na [matriz do Calamares](docs/workstation/qa-calamares.md) antes de promover uma candidata.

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

Para preparar a Live atual, use a candidata autenticada recuperada, com K0, Target, Calamares e Recovery reaproveitados. A publicação da candidata mantém a assinatura GPG do manifesto. [Procedimento de reempacotamento](docs/workstation/recuperar-ambiente.md#live-uefi-para-homologação-da-instalação)

Quando for necessário reconstruir componentes, confirme o backup de insumos, a importação autenticada e a fila de `make plan-packages` antes de `make packages`. Em uma interrupção, consulte o log e os pontos de retomada. [Reconstrução](docs/workstation/reprodutibilidade.md)

## Estado

A candidata atual passou pela instalação em disco virtual vazio e pelo primeiro boot até o GNOME no QEMU/OVMF e no VMware. O teste físico fica pendente. [Matriz do Calamares](docs/workstation/qa-calamares.md)
