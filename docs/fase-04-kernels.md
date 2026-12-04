# Fase 04 — K0 Recovery, K1 Virtual e K2 físico

A Tarefa 2 usa a série estável 6.18 do snapshot Gentoo fixado em
`manifests/gentoo-repository.lock`. A revisão 6.18.65 tem a keyword estável
`amd64` nesse snapshot. Os módulos NVIDIA Open 595.112.07, também estáveis
no snapshot, são compilados contra o K2. K3 fica adiado.

| Variante | Kernel | Finalidade |
| --- | --- | --- |
| K0 Recovery | `6.18.65-gentoo-dist-bin` | Kernel genérico oficial, initramfs próprio com shell e ferramentas Btrfs, disco virtual e armazenamento físico |
| K1 Virtual | `6.18.65-gentoo-prata-k1` | Kconfig para VMware, incluindo LSI Logic, PVSCSI, e1000, e1000e, VMXNET3, VMCI e vmwgfx |
| K2 físico | `6.18.65-gentoo-prata-k2` | Configuração conservadora para o Ryzen 7 5700X e a B550M PRO-VDH WiFi, com NVMe, AMD P-State, USB xHCI, RTL8111/8168, Intel AC 3168 e áudio HDA |

K1 e K2 partem da configuração do kernel Gentoo binário fixado. Os
fragmentos em `config/kernel/` mantêm a configuração de CPU genérica da
distribuição e desativam sched_ext. O K2 incorpora microcódigo AMD ao
initramfs e leva os módulos NVIDIA Open e firmware GSP no pacote. A
instalação do espaço de usuário NVIDIA correspondente e a validação da
RTX ficam para as etapas de drivers e hardware físico.

## Construção na Builder

O script usa o filesystem Linux interno da Builder. Obtenha os dois
pacotes fixados pelo Portage e os distfiles do firmware e do driver
pelo repositório já autenticado. A configuração-base e o binário K0 são
obtidos do pacote oficial `gentoo-kernel-bin`.

```bash
USE=-experimental emerge --noreplace --oneshot =sys-kernel/gentoo-sources-6.18.65
emerge --noreplace --oneshot =sys-kernel/gentoo-kernel-bin-6.18.65
repo=/var/db/repos/gentoo
ebuild "$repo/sys-kernel/linux-firmware/linux-firmware-20261019.ebuild" fetch
ebuild "$repo/x11-drivers/nvidia-drivers/nvidia-drivers-595.112.07-r2.ebuild" fetch

bash build/build-kernel.sh k0
bash build/build-kernel.sh k1
bash build/build-kernel.sh k2
```

Os pacotes saem em `/var/lib/gentoo-performance/kernel/releases/`. Cada um
contém kernel, módulos, configuração efetiva, initramfs, manifesto e
checksums. Os initramfs fornecem os drivers antes de acessar o rootfs e
recebem o UUID da instalação por meio da entrada UEFI.

## Instalação e teste na Testing

Transfira as cópias dos pacotes K0 e K1 para a Testing e execute como root,
a partir do checkout dos scripts. A Testing deve estar inicializada
via UEFI, com Btrfs em `/` e o ESP montado. Mantenha o boot padrão
existente durante a validação por seleção única.

```bash
bash build/install-kernel.sh /caminho/k0.tar.zst
bash build/install-kernel.sh /caminho/k1.tar.zst
bootctl set-oneshot prata-k1.conf
systemctl reboot
# Depois do boot do K1:
bash tests/boot/check-kernel.sh k1
bootctl set-oneshot prata-k0.conf
systemctl reboot
# Depois do boot do K0:
bash tests/boot/check-kernel.sh k0
```

O menu também oferece `prata-k0-console.conf`, que abre um shell no
initramfs antes da troca para o rootfs real. Nesse shell, o rootfs montado
fica acessível em `/sysroot`. A entrada K2, `prata-k2.conf`, é gerada
quando o pacote físico é instalado no destino.

## Aprovação da Tarefa 2 em 04/12/2026

- [x] **K1 Virtual.** Boot UEFI com a entrada `prata-k1.conf`, initramfs
  K1, systemd e rootfs Btrfs. Drivers `mptspi`, `e1000` e `vmwgfx`
  carregados na Testing.
- [x] **K0 Recovery.** Boot UEFI com a entrada `prata-k0.conf` e o
  initramfs genérico K0. Uma segunda montagem Btrfs do mesmo rootfs em
  modo somente leitura confirmou acesso ao sistema instalado. A
  validação usou a entrada de boot normal do K0.
- [x] **K2 físico.** Pacote verificado com kernel, módulos, initramfs e
  microcódigo AMD. Os cinco módulos NVIDIA Open 595.112.07 apresentaram
  o vermagic do K2 e as dependências de `nvidia_drm` foram resolvidas
  na árvore extraída do pacote. O ESP da Testing recebeu a entrada
  `prata-k2.conf`.
- [ ] **Boot do K2.** Pendente de validação no hardware físico.

As cópias locais dos pacotes ficam em `artifacts/kernels/`. Os hashes
conferidos na Builder, no Windows e na Testing constam em
`manifests/fase-04-kernels-sha256.txt`. O snapshot VMware
`pre-kernels-prata-2026-12-04` registra o estado anterior da Testing.
O K1 ficou como entrada padrão após um novo boot confirmado. A entrada
original `testing.conf` continua disponível no menu.
