# Arquitetura do PrataOS Personal Performance

PrataOS usa Gentoo AMD64 multilib, systemd e GNOME. O perfil instalado é otimizado para Ryzen Zen 3. A Live e a Recovery usam um perfil genérico. [Guia de construção](docs/construir-live.md) · [Roadmap](ROADMAP.md)

## Construção

- O preflight fixa o Stage 3 e o snapshot Gentoo. A receita usa uma área Btrfs dedicada, um lock por `BUILD_ROOT` e diretórios separados por execução para insumos, logs e saídas. [Preflight](build/personal-preflight.sh) · [Snapshot Gentoo](manifests/gentoo-repository.lock)
- O build cria quatro árvores isoladas. O Target é o sistema instalado. O Replay confere o Target com seus GPKGs em uma reinstalação sem rede. Live e Recovery têm inventários próprios. Os chroots isolam montagens e processos e a receita libera rede nas fases de download. [Isolamento](build/personal-chroot.sh) · [Inventário por árvore](manifests/live-uefi-20261213/)
- O K0 genérico vem do Gentoo e atende à Live, à Recovery e ao primeiro boot do sistema instalado. O K3 é compilado com o Kconfig da referência, os patches da receita e otimizações Zen 3. O perfil NVIDIA privado usa o driver 620.85.02 e compila os módulos Open Kernel Modules para o K3. [Configuração do K3](manifests/live-uefi-20261213/k3.config) · [Configurações versionadas](config/README.md)

## Instalação e inicialização

A Live transporta o sistema em SquashFS e o Calamares verifica o payload antes de gravar a GPT. O instalador usa uma ESP FAT32 dedicada e uma raiz Btrfs. A receita UEFI prepara o rEFInd com K0 como opção padrão e K3 no menu do disco instalado. A Recovery fornece um ambiente separado com K0. [Módulos do Calamares](config/calamares/settings.conf) · [Homologação](docs/construir-live.md#homologação)

O inventário anterior da workstation e a origem da ISO reempacotada estão preservados no histórico. [Arquitetura anterior](https://github.com/PabloAPrata/PrataOS/blob/c57b26baf7d13b84afe2c0ac08a746eb8733e9e6/ARCHITECTURE.md) · [Registro da candidata testada](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/recuperar-ambiente.md#live-uefi-para-homologação-da-instalação)
