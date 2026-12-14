# PrataOS Personal Performance

Gentoo AMD64 multilib para a workstation Ryzen 7 5700X e RTX 5060 Ti. O Target e o Replay usam Zen 3, e as mídias mantêm o perfil genérico. A instalação usa Calamares e a inicialização UEFI usa rEFInd. [Instalador](docs/workstation/instalador-live.md)

Para construir em uma máquina limpa, use o [guia da Live a partir de fontes públicas](docs/construir-live.md). Ele aponta para o inventário de versões e para a validação em VM.

`make check` roda os testes locais sem formatar discos. `make inventory OUT=/caminho/novo` registra a coleta em um diretório privado. O inventário inclui identificadores de dispositivos e deve ficar fora do Git.

## Padrões da instalação

Português do Brasil (`pt_BR.UTF-8`) é o idioma inicial do Calamares, do GNOME e do sistema. O seletor de idioma continua disponível durante a instalação. O dicionário pt-BR do Hunspell fica disponível para os aplicativos GNOME compatíveis e é a preferência inicial no Firefox e no Thunderbird.

O teclado Estados Unidos (Internacional) usa teclas mortas. Apóstrofo seguido de `c` ou `C` dá `ç` ou `Ç`. O Calamares permite trocar o layout durante a instalação e o GNOME permite ajustá-lo depois. O mouse usa o perfil plano por padrão, com sensibilidade ajustável nas Configurações.

O destino inclui htop, Gentoolkit, o comando `tree`, os portais XDG do GNOME e GTK, Loupe, File Roller, Thunderbird, VLC, Decibels e Bitwarden Desktop, além do BlueZ com `bluetooth.service` habilitado. Portage e Flatpak ficam disponíveis para gerenciar aplicativos. O build físico compila Firefox com Clang, Wayland e as flags Zen 3 do perfil. A aceleração gráfica segue a detecção do Firefox. PGO e LTO ficam para ensaios separados.

O Decibels 49.6.1 é empacotado pelo overlay local `prata-desktop`. A receita e o patch TypeScript vêm do ebuild GURU 49.6.1-r1. O Manifest fixa o código-fonte oficial e o pacote é incluído no Stage 4 para instalação offline. [GNOME Decibels](https://gitlab.gnome.org/GNOME/decibels) · [Receita GURU](https://gitweb.gentoo.org/repo/proj/guru.git/tree/media-sound/decibels)

## Estado

A candidata reempacotada passou pela instalação em disco virtual vazio e pelo primeiro boot até o GNOME no QEMU/OVMF e no VMware. A construção integral e o teste físico ficam pendentes. [Matriz do Calamares](docs/workstation/qa-calamares.md) · [Reempacotamento da candidata testada](docs/workstation/recuperar-ambiente.md#live-uefi-para-homologação-da-instalação)
