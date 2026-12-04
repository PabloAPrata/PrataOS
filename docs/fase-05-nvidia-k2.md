# Fase 05 — NVIDIA para o K2

A Tarefa 3 fixa `x11-drivers/nvidia-drivers-595.112.07-r2`, estável para
amd64 no snapshot Gentoo `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`. O
catálogo do driver identifica a RTX 5060 Ti (`10de:2d04`) com suporte
`kernelopen`. [Gentoo Packages](https://packages.gentoo.org/packages/x11-drivers/nvidia-drivers)

O pacote reaproveita o kernel `6.18.65-gentoo-prata-k2` e os seus cinco
módulos abertos 595.112.07, com o mesmo binário e a mesma configuração da
Tarefa 2. O Portage instala o espaço de usuário NVIDIA 595.112.07 de
32 e 64 bits e os componentes EGL para Wayland e X11. O perfil físico fixa
a versão do driver e entrega os módulos e o firmware pelo pacote do K2.
O perfil virtual seleciona Mesa com VMware e lavapipe.

O initramfs físico inclui `nvidia`, `nvidia_modeset` e `nvidia_drm`
para carregamento antecipado, os dois arquivos GSP declarados pelo
módulo, opções `modeset=1 fbdev=1` e o microcódigo AMD. Os módulos
`nvidia_uvm` e `nvidia_peermem` ficam disponíveis no rootfs. As
entradas K0 e K1 usam seus próprios initramfs.

## Construção na Builder

Com o rootfs base da Fase 03 e o pacote K2 da Fase 04 disponíveis, execute
como root na Builder.

```bash
bash build/build-nvidia-k2-userspace.sh build
bash build/build-nvidia-k2-initramfs.sh
bash build/build-nvidia-k2-userspace.sh verify
bash build/package-nvidia-k2.sh
```

O pacote `nvidia-k2-595.112.07.tar` reúne o K2 físico, os binpkgs, o
perfil e os scripts de instalação. A cópia na Builder está em
`/var/lib/gentoo-performance/nvidia-k2/` e a cópia no Windows está em
`artifacts/nvidia-k2/`.

## Instalação no Gentoo físico

Use o pacote em um rootfs Gentoo baseado no mesmo snapshot, com Btrfs,
UEFI e systemd-boot. O script verifica os checksums, aplica o perfil
físico, instala os binpkgs locais e registra `prata-k2.conf`.

```bash
tar -xf nvidia-k2-595.112.07.tar
sudo bash nvidia-k2/install.sh
```

A versão NVIDIA está bloqueada no perfil físico para manter as
bibliotecas compatíveis com os módulos já compilados. Uma atualização
do driver requer um novo pacote conjunto. A política de Secure Boot da
instalação física continua sujeita à decisão da etapa de migração.

## Validação na Builder em 04/12/2026

- [x] `vermagic` dos cinco módulos e dependências de `nvidia_drm`,
  `nvidia_uvm` e `nvidia_peermem` conferidos para o K2 exato.
- [x] Initramfs inspecionado após a extração. Versões dos três módulos
  do boot, GSP, microcódigo AMD e configuração DRM conferidos.
- [x] Binpkgs instalados pelo Portage com rede isolada numa cópia limpa do
  rootfs. Bibliotecas ELF32 e ELF64, dependências dinâmicas, os
  descritores Vulkan e EGL e a resolução dos módulos K2 foram conferidos
  nessa cópia. A base virtual manteve Mesa.
- [x] SHA-256 conferido na Builder e no Windows. O manifesto externo
  está em `manifests/fase-05-nvidia-k2-sha256.txt`.

O carregamento do driver na RTX, DRM/KMS, a sessão Wayland e o Vulkan
continuam pendentes de validação no hardware físico.
