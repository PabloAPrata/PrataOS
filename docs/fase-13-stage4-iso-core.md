# Tarefa 6 — Stage 4, ISO Core e mídia de recuperação

## Artefatos

| Arquivo | Conteúdo |
| --- | --- |
| `gentoo-prata-core-stage4.tar.zst` | Rootfs Core AMD64 multilib com systemd, Plasma e manifesto de pacotes |
| `gentoo-performance-core-amd64.iso` | Live UEFI com K0, instalador offline, Stage 4 e pacotes de kernel |
| `gentoo-performance-recovery-amd64.iso` | Live UEFI independente com K0, ferramentas Btrfs e recuperação da ESP |

O Stage 4 parte de uma cópia do rootfs de build no snapshot Gentoo
fixado. A cópia remove homes, caches de compilação, chaves SSH de host,
o chaveiro local do Portage, hashes de senhas, o identificador da máquina
e configurações de rede vinculadas à Builder. A auditoria do arquivo
compactado precisa passar antes da publicação.
O build incorpora as correções de Flatpak e entrada da Tarefa 4 e
grava os pacotes instalados em `/usr/share/prata/installed-packages.txt`.
Os perfis virtual e físico escolhem os respectivos pacotes de kernel
durante a instalação. Ambos recebem uma entrada K0 de recuperação.

O ambiente Live parte do Stage 3 oficial assinado, usa a versão K0
`6.18.65-gentoo-dist-bin` e inicia a partir do SquashFS com Dracut.
A ferramenta de montagem `create-iso.sh` do Catalyst 4.2.0 gera
as imagens UEFI. A montagem do rootfs Live e o deploy do Stage 4 são
feitos pelos scripts do projeto.
[Código do gerador de ISO do Catalyst](https://github.com/gentoo/catalyst/blob/master/targets/support/create-iso.sh)

## Construção na Builder

Aplicar os arquivos `media.package.use` e `media.package.accept_keywords`
de `config/builder/` nos diretórios correspondentes do Portage na Builder.
A exceção para Catalyst 4.2.0 é específica da ferramenta de build.
Com os artefatos K0, K1 e NVIDIA/K2 das etapas anteriores disponíveis,
executar na Builder:

```bash
GRUB_PLATFORMS='efi-32 efi-64' emerge --oneshot \
  =dev-util/catalyst-4.2.0 sys-boot/grub dev-libs/libisoburn sys-fs/mtools \
  sys-fs/squashfs-tools sys-fs/dosfstools sys-apps/gptfdisk sys-fs/cryptsetup
bash build/build-stage4.sh "$(git rev-parse HEAD)"
bash build/build-media.sh
```

A saída fica em `/var/lib/gentoo-performance/media/releases/`.
Os relatórios El Torito registram a entrada de boot UEFI de cada ISO.

## Instalação limpa e recuperação

Na mídia Core, identifique o disco vazio por `/dev/disk/by-id/` e
escolha o perfil `virtual` ou `physical`. O instalador verifica
o manifesto SHA-256 e o arquivo Stage 4 antes do plano. A instalação
pede as senhas da conta local e de root e só grava o disco depois da
confirmação indicada pelo plano de armazenamento.

```bash
prata-install /dev/disk/by-id/IDENTIFICADOR virtual prata usuario
```

O instalador extrai o Stage 4, gera o fstab, cria a conta local e
publica na ESP o systemd-boot e os kernels do perfil e de recuperação.
O modo físico usa o conjunto NVIDIA/K2 já empacotado. Sua validação
depende do hardware físico. O fluxo implementado é o de disco vazio
com ESP dedicada e Btrfs.

A mídia Recovery abre o console local K0. Identifique as partições
do sistema a recuperar por PARTUUID antes de executar
`prata-recovery restore ROOT_PARTUUID ESP_PARTUUID NOME`.
[Contrato de armazenamento e recuperação](contrato-armazenamento-recuperacao.md)

## Validação na Testing VMware

| Verificação | Resultado |
| --- | --- |
| Integridade dos artefatos | SHA-256 conferido na Builder e após a cópia para o Windows. O Stage 4 passou na auditoria e contém 818 registros de pacotes. |
| Boot da ISO Core | K0 iniciou em UEFI a partir do SquashFS, com apenas a interface de loopback. |
| Recusa de payload corrompido | Os quatro arquivos modificados foram recusados antes de qualquer gravação. O disco continuou sem partições e sem assinaturas. |
| Instalação limpa offline | Instalador verificou o payload, mostrou o plano e recebeu confirmação para o VMDK vazio de 40 GiB com WWN final `8184e6b3`. Criou ESP FAT32 de 2 GiB e Btrfs com os oito subvolumes. |
| Boot do sistema instalado | Sem a ISO conectada, o systemd-boot iniciou o K1 `6.18.65-gentoo-prata-k1` em UEFI. O sistema montou `@root` e a ESP, gerou um `machine-id`, aceitou o login de `qauser` e deixou o SDDM ativo. |
| Boot da ISO Recovery | K0 iniciou em UEFI com o VMDK desconectado. O console disponibilizou `prata-recovery`, `btrfs` e `bootctl`. |

O relógio virtual defasado gerou avisos de data futura durante a extração.
O instalador terminou com código zero e o sistema instalado iniciou pelo disco.
O perfil físico com K2 e NVIDIA aguarda teste no hardware alvo.

- [Manifesto do Stage 4](../manifests/fase-13-stage4.txt)
- [Pacotes instalados](../manifests/fase-13-stage4-packages.txt)
- [SHA-256 dos artefatos](../manifests/fase-13-media-sha256.txt)
