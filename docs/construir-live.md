# Construir o PrataOS em uma máquina limpa

O fluxo compila o sistema a partir do Gentoo e gera o K3 otimizado para Zen 3. A ISO inicia pelo rEFInd e instala o PrataOS pelo Calamares. Depois da instalação, o rEFInd do disco oferece K0 como opção padrão e K3 no menu. As versões e configurações foram obtidas da candidata de referência.

## Ambiente

Instale o Gentoo AMD64 systemd multilib em uma VM UEFI com CPU compatível com Zen 3. Reserve um volume Btrfs para `/work` com pelo menos 180 GiB livres no início e 40 GiB de margem durante o build. Execute os comandos como root nessa VM. [Manual Gentoo AMD64](https://wiki.gentoo.org/wiki/Handbook:AMD64)

```bash
export MAKEOPTS="-j14"
emerge --ask --jobs=1 dev-vcs/git net-misc/curl app-arch/dpkg app-crypt/gnupg dev-lang/python
git clone https://github.com/PabloAPrata/PrataOS.git
cd PrataOS
install -d -m 0700 /work/build
bash build/prepare-public-sources.sh /work/prata-public
source /work/prata-public/prata-public.env
```

O script baixa e valida o Stage 3, prepara o snapshot Gentoo fixado e disponibiliza o extrator SquashFS usado pelo Calamares. Ele para se um arquivo estiver indisponível ou se uma versão do inventário faltar na árvore. [Stage 3 oficial](https://distfiles.gentoo.org/releases/amd64/autobuilds/20261129T170102Z/) · [Snapshot Gentoo](https://github.com/gentoo/gentoo/commit/c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c)

Na configuração do Portage da VM, ajuste a seção `[gentoo]` para `location = /work/prata-public/gentoo` e `auto-sync = no`. `portageq get_repo_path / gentoo` deve apontar para essa árvore. Instale a toolchain e as ferramentas da imagem:

```bash
install -d /etc/portage/package.use
printf '%s\n' '=sys-kernel/gentoo-kernel-bin-6.18.65 -generic-uki' \
  '=sys-apps/systemd-261.2 boot ukify' 'sys-fs/squashfs-tools zstd' \
  > /etc/portage/package.use/prata-build-host
emerge --ask --jobs=1 =sys-kernel/gentoo-kernel-bin-6.18.65 \
  =sys-apps/systemd-261.2 =sys-boot/refind-0.14.2-r5 \
  sys-libs/libcap sys-apps/util-linux sys-apps/coreutils app-crypt/gnupg \
  app-arch/tar net-misc/rsync app-arch/zstd sys-kernel/dracut =sys-devel/gcc-16.2.1_p20260926 \
  =sys-devel/binutils-2.47 dev-build/make sys-devel/bc sys-devel/flex sys-devel/bison \
  =dev-util/pahole-1.31 app-arch/xz-utils sys-devel/patch app-portage/cpuid2cpuflags \
  sys-fs/squashfs-tools dev-libs/libisoburn sys-apps/kmod dev-libs/glib \
  dev-lang/python dev-libs/openssl sys-fs/dosfstools sys-fs/mtools sys-fs/cryptsetup
```

O K0 genérico vem do Gentoo `6.18.65`. O K3 usa `gentoo-sources-7.3.7`, o Kconfig efetivo da referência e os patches da receita, com `-march=znver3`. O sistema instalado usa `-march=znver3 -O2 -pipe` em C/C++ e `-C target-cpu=znver3` em Rust, com as exceções por pacote da receita. A Live e a Recovery usam o perfil genérico. O inventário fixa 811 pacotes no destino, 793 na Live e 518 na Recovery, incluindo Calamares `3.4.2-r2`, GNOME `50.6` e NVIDIA `620.85.02`. [Pacotes, versões, USE, ABI e Kconfig](../manifests/live-uefi-20261213/) · [Flags do sistema instalado](../config/portage/make.zen3.conf)

## Construção

Prepare uma identidade local de construção uma vez. O script guarda as chaves fora do repositório. Use `NVIDIA_LICENSE=private` somente se você aceitar a licença NVIDIA para inclusão do driver na sua imagem privada.

```bash
export BUILD_ROOT=/work/build COMMIT=$(git rev-parse HEAD)
export NVIDIA_LICENSE=private
bash build/prepare-local-build-identity.sh /root/prata-identity
source /root/prata-identity/prata-local.env
export GPG_TTY=$(tty)
make preflight
export RUN=IDENTIFICADOR_EXIBIDO_PELO_PREFLIGHT
make rootfs plan-packages
```

Revise a fila do Portage. As listas fixam as versões e variantes de Target, Live e Recovery. A receita confere as árvores antes de gerar as imagens. A compilação usa `MAKEOPTS="-j14"` e Portage `--jobs=1`.

```bash
make packages kernel stage4 iso test
make release
```

As ISOs `prata-personal-live.iso` e `prata-personal-recovery.iso` ficam em `$BUILD_ROOT/candidates/$RUN`.

## Homologação

Em 13/12/2026, a Live reempacotada instalou o PrataOS pelo Calamares em disco vazio no QEMU/OVMF (pendrive virtual) e no VMware (DVD virtual). Nos dois testes, o sistema instalado chegou ao GNOME após a remoção da mídia. [Registro da candidata testada](https://github.com/PabloAPrata/PrataOS/blob/22f801f4ce31ed5c09b9d5090081a6c1007b7af5/docs/workstation/recuperar-ambiente.md#live-uefi-para-homologação-da-instalação)

Para validar uma Live produzida por este guia, repita a instalação em disco vazio nos dois hipervisores. Confira o menu rEFInd da mídia, a conclusão do Calamares e o primeiro boot pelo disco com K0 e a conta criada no instalador. Confirme também a inicialização da Recovery.

A reconstrução integral deste guia e a homologação em hardware físico continuam pendentes.
