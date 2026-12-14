# Reempacotar o Target autenticado da ISO histórica

> Registro histórico da recuperação inicial e da fila Portage. Para reempacotar a Live atual, siga o [procedimento UEFI](recuperar-ambiente.md#live-uefi-para-homologação-da-instalação).

A rota principal preserva o userspace Zen 3, K3, K0 e NVIDIA da candidata `fc47a513f623.RIUBwCTb`. A Live histórica contém o `target.squashfs`, acompanhado do manifesto e assinatura da chave GPG da release. O alvo usa K3 `7.3.7-gentoo-prata-k3-baseline-fc47a513f623-RIUBwCTb` e cinco módulos NVIDIA `620.85.02` com CMS e vermagic conferidos. A receita aplica os hooks atuais de boot e teclado ao Target autenticado e mantém o conteúdo de `/boot` e `/usr/lib/modules`. A Live requer a revisão r2 do Calamares.

## Suporte a SquashFS Zstd

O host precisa de `mksquashfs` e `unsquashfs` com Zstd. O preflight cria uma imagem de prova e compara o arquivo extraído com o original. A Live também precisa ler o Target com Zstd porque o módulo nativo `unpackfsc` do Calamares chama `unsquashfs`. Builds comuns habilitam `sys-fs/squashfs-tools zstd` no perfil genérico da Live.

A Live histórica contém uma versão que só lê gzip. Na recuperação, disponibilize as duas ferramentas no host e informe em `PRATA_RECOVERED_UNSQUASHFS` o caminho absoluto do `usr/bin/unsquashfs` extraído do pacote Ubuntu Noble amd64 `squashfs-tools 1:4.6.1-1build1`. Confira a assinatura do `InRelease`, o SHA-256 do índice `Packages.xz` e o SHA-256 do `.deb` antes de extrair. O pacote autorizado tem SHA-256 `87fae263846bab255d4a51ad9fc623685497ad830db60758dde39589c9fdadcb`. A receita confere o SHA-256 do executável e o instala no diretório privado do instalador da Live. O teste final em chroot offline usa o mesmo PATH do Calamares para ler um arquivo do Target. [Verificação do arquivo Ubuntu](https://documentation.ubuntu.com/security/software-integrity/archive-verification/)

## Atualizar a configuração do instalador de uma candidata assinada

Use esta rota se a candidata recuperada já passou pela validação estática e o teste de abertura do Calamares encontrou um problema de configuração. A validação no VMware com a revisão 3.4.2-r2 encontrou a ausência do campo obrigatório `slideshow`. A identidade visual passou a declarar a imagem já fornecida e a desativação do envio de logs.

Na sessão privada de assinatura, configure `PRATA_RECOVERED_ISOS` e o `PRIVATE_ENV` como na reconstrução inicial. A variável `PRATA_SIGNED_LIVE_CONFIG_SOURCE` aponta para a pasta `candidate` de um reempacotamento anterior no mesmo `BUILD_ROOT`. Deixe `PRATA_INSTALLER_LIVE_SEED` sem valor e execute o reempacotador para o mesmo RUN. A receita verifica o manifesto anterior com a chave original, monta a raiz Live autenticada por dm-verity e aplica os arquivos do instalador num overlay local. A Recovery, o Target e os comprovantes de preservação são reaproveitados byte a byte. A nova UKI Live conserva o K0 e o initramfs e incorpora o hash dm-verity atualizado. Assine o manifesto novo e repita os ensaios da Live e do instalador com a nova mídia.

Se a sessão for interrompida depois de `REPACK_FASE=assinatura e validação do manifesto`, preserve a pasta de `REPACK_ROOT`. A partir da raiz da mesma revisão da receita, na sessão privada com `BUILD_ROOT` e `RELEASE_GNUPGHOME` definidos, retome a validação e a assinatura do manifesto com o seguinte comando.

```bash
bash build/finalize-signed-live-config.sh "$RUN" "$PRATA_SIGNED_LIVE_CONFIG_SOURCE" "$REPACK_ROOT"
```

A retomada verifica os hashes dos arquivos reaproveitados e da Live, a UKI e a raiz dm-verity. A inspeção estática usa esses arquivos na mesma área privada. O Pinentry pede a senha da chave GPG original se o manifesto ainda estiver sem assinatura. Após validar a assinatura, a receita move a saída para `REPACK_ROOT/candidate`.

## Evidência de assinatura GPG

Em 12/12/2026 às 23h48 (Brasília), a prova local validou o SHA-256 e a descriptografia autenticada do backup, a assinatura histórica e uma assinatura nova sobre um desafio descartável. O fingerprint da chave primária foi `B1255EF273E6A0F233F08B7EC0030E9C3EC07340`. O recibo local de etapas terminou em `PROVA_ASSINATURA_VERIFICADA` e tem SHA-256 `bae9fe1785e3994324dd47678f0d984c28339a6f236ce4ab0091dfcdc6532d87`. A sessão usou um Linux temporário sem acesso aos SSDs físicos e descartou a cópia de trabalho da chave ao encerrar.

## Decisão sobre as identidades

- **EFI disponível.** Use o certificado e a chave originais para assinar as novas UKIs de Live e Recovery. As UKIs instaláveis e o rEFInd do Target preservam suas assinaturas originais.
- **EFI indisponível, certificado de módulos ainda confiável.** Após autorização para a identidade EFI nova, assine as UKIs de Live e Recovery e troque somente as assinaturas PE de rEFInd e das UKIs K0/K3 instaláveis. A receita verifica o EFI original antes de remover suas assinaturas nas cópias. Compare `.linux`, `.initrd`, `.cmdline`, `.osrel` e `.uname` de K0/K3 após a troca. Acrescente somente o certificado EFI autorizado à `db` virtual primeiro. A falta da chave privada de módulos permite conservar os módulos originais já assinados enquanto sua identidade continuar confiável. Para futuras alterações de módulos, o K3 mantém sua política de assinatura.
- **Certificado de módulos precisa ser substituído.** O K3 tem `CONFIG_MODULE_SIG_FORCE=y`, `CONFIG_SECONDARY_TRUSTED_KEYRING=y`, `CONFIG_INTEGRITY_MACHINE_KEYRING=y` e `CONFIG_INTEGRITY_PLATFORM_KEYRING=y`. A fonte Linux auditada encaminha a `db` UEFI a `.platform`, enquanto a verificação de módulos procura a confiança secundária. Uma chave nova na `db` não disponibiliza a confiança necessária. Uma cadeia validada pelo certificado já confiável exigiria sua chave privada. Existe uma rota teórica com shim, MOK e `MokListTrustedRT` para `.machine`, que muda o fluxo de confiança e exigiria validação própria. Preserve a rota direta rEFInd/UKI. Se o requisito incluir a retirada da confiança do certificado de módulos original, reconstrua K3 e módulos com a identidade nova. [Assinatura de módulos no Linux](https://docs.kernel.org/admin-guide/module-signing.html) · [Importação de certificados UEFI](https://github.com/torvalds/linux/blob/master/security/integrity/platform_certs/load_uefi.c)

Nesse terceiro caso, use o Kconfig analítico recuperado do Target, cujo SHA-256 é `e00b4d1505b58ba443016894acfbe55ce83797e0a65172ba7bd2d731bbf4ffc7`. Prepare as fontes `gentoo-sources-7.3.7`, genpatches `7.3-9`, Kconfig K2 e os fragmentos `personal.config`, `k3-hardware.config` e `personal-secure-boot.config` do projeto. Preserve o patch Zen 3 e exija a evidência de `-march=znver3` do Kbuild. Confira `PREEMPT_LAZY`, 300 Hz, `NO_HZ_FULL`, BTF, lockdown e imposição de assinatura. Antes de `bzImage modules`, simule `olddefconfig` no diretório de objetos autorizado e revise o diff contra o Kconfig autenticado. Aceite somente as alterações aprovadas de release e caminho do certificado de confiança. Compile os cinco NVIDIA para o mesmo objeto e valide versão, vermagic, BTF, símbolos, CMS e dependências. Guarde o Target/K3 originais como referência e mantenha K0 como recuperação.

## Fila aprovada e estimativas

| Etapa | Trabalho indispensável | Previsão inicial |
| --- | --- | --- |
| Preparar Gentoo | Com autorização física, isolar o Kingston e instalar Gentoo no Fanxiang, com ESP própria, Btrfs privado e swap de 32 GiB. Verificar ferramentas, espaço, AMD-V, `/dev/kvm`, OVMF e swtpm. | 45–120 min com mídia confiável, Stage 3 e ferramentas binárias compatíveis disponíveis. |
| Resolver a Live | A simulação foi concluída em um clone volátil da Live autenticada por dm-verity, com snapshot, USE e ABI preservados. Repita no ambiente de construção antes de autorizar a execução. | 10–30 min para restaurar e repetir a simulação com os insumos locais. |
| Compilar | `=app-admin/calamares-3.4.2-r2::prata-desktop` no perfil genérico, `MAKEOPTS="-j14"`, Portage `--jobs=1`. Empacotar o r2 e somente as dependências faltantes no bundle Live autenticado. | 5–25 min para o r2 com as dependências atendidas. Alterações na fila retornam para aprovação antes de compilar. |
| Reempacotar | Aplicar os hooks no Target, verificar os hashes de `/boot` e dos módulos extraídos da nova imagem, instalar o r2 em modo exclusivamente binário e gerar e assinar ambas as mídias. | 30–90 min no Fanxiang, incluindo SquashFS, dm-verity, Dracut e releitura das ISOs. |
| Homologar | VMware e QEMU/OVMF com estados independentes e Windows 11 virtual. Provar Live/Recovery, instalação integral, particionamento, rEFInd automático, Windows como padrão, K0/K3, boot direto do Windows, testes negativos de assinatura, dm-verity e rollback. | 4–8 h para ambas as matrizes, com Windows virtual de referência já preparado. |

Os tempos são estimativas de planejamento. A rota principal prevê **35–115 min para compilação e reempacotamento** com as dependências prontas. Se a identidade de módulos tiver de mudar, acrescente **30–90 min de K3** e **2–10 min dos módulos NVIDIA**, além de resolver ferramentas eventualmente ausentes. Os 2.950 GPKGs locais sem assinatura continuam em quarentena. O reaproveitamento do Target autenticado inclui todos os binários instalados nele, inclusive K3 e NVIDIA na rota principal.

### Fila resolvida em 12/12/2026

O Portage retornou **uma compilação e seis instalações binárias** no snapshot `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`. A simulação usou `--with-bdeps=y`, `--binpkg-respect-use=y`, `--binpkg-changed-deps=y`, `--update`, `--getbinpkg=n` e os GPKGs assinados pelo Gentoo. QtBase, KPMcore e `efibootmgr` permanecem instalados. O JSONCPP `1.9.8`, build 2, foi recuperado do binhost oficial e passou na verificação de assinatura e na resolução. [Opções do Portage](https://github.com/gentoo/portage/blob/master/man/emerge.1)

| Operação | CPV | Build ID |
| --- | --- | --- |
| Compilar e empacotar | `app-admin/calamares-3.4.2-r2::prata-desktop` | Novo |
| Binário Gentoo | `dev-qt/qttools-6.11.3` | 2 |
| Binário Gentoo | `dev-build/cmake-4.3.5` | 1 |
| Binário Gentoo | `dev-libs/jsoncpp-1.9.8` | 2 |
| Binário Gentoo | `dev-libs/libuv-1.52.1` | 3 |
| Binário Gentoo | `app-crypt/rhash-1.4.6-r1` | 1 |
| Binário Gentoo | `kde-frameworks/extra-cmake-modules-6.31.0` | 1 |

O ebuild selecionou `USE="livecd -debug -test"` e `PYTHON_SINGLE_TARGET=python3_14`. O tarball de Calamares e o patch Gentoo conferiram com o Manifest do overlay. Use `build/plan-recovered-calamares.sh INSUMOS` dentro de um clone autenticado com camada temporária. `INSUMOS` contém `overlay`, `gentoo-release.gpg`, `binpkgs.tar` e o `SHA256SUMS` dos arquivos transferidos. O script verifica e indexa o cache local e executa apenas `emerge --pretend` com `MAKEOPTS=-j14` e `--jobs=1`. Compare a resolução com esta fila e leve qualquer ebuild adicional para aprovação.

Após a prova GPG, use `build/plan-recovered-calamares.sh INSUMOS --build-approved DESTINO_VAZIO` no clone. Inclua os dois distfiles autenticados em `INSUMOS/distfiles`, listados no `SHA256SUMS`. A receita repete o plano e exige os sete CPVs e build IDs aprovados antes de instalar os seis binários assinados. O r2 é exportado em cache novo a partir do ebuild, sem instalação. A estação de assinatura recebe esse GPKG de origem conhecida, o plano, o log e o manifesto. Ela autentica o GPKG e o manifesto com a chave original antes de a Live importar o pacote. Os GPKGs históricos em quarentena ficam fora desse fluxo. [Assinaturas GPKG no Portage](https://github.com/gentoo/portage/blob/master/man/make.conf.5)

## Executar a fila em um clone da Live

Prepare primeiro o [host Gentoo isolado no Fanxiang](instalar-host-gentoo-fanxiang.md). Monte o volume de insumos somente leitura. Em um terminal Linux root com o checkout limpo, `INSUMOS` aponta para a raiz do pacote de transporte com as duas ISOs, os certificados públicos e `portage-insumos`. Verifique o manifesto de transporte antes de usar o conteúdo. A receita valida as duas ISOs históricas, a UKI e o dm-verity da Live. A camada temporária fica dentro do `BUILD_ROOT` e a execução do Portage ocorre sem rede.

```bash
cd /caminho/para/checkout/PrataOS
export BUILD_ROOT=/var/lib/prata-build
read -er -p 'Diretório de insumos montado somente leitura: ' INSUMOS
INSUMOS=$(realpath -e -- "$INSUMOS")
(cd "$INSUMOS"; sha256sum --strict --quiet -c SHA256SUMS.transporte)
bash build/run-recovered-calamares.sh "$INSUMOS"
# Se ainda precisar produzir o mesmo GPKG da fila aprovada:
bash build/run-recovered-calamares.sh "$INSUMOS" --build-approved
```

Use o diretório `PRATA_CALAMARES_SEED` após `PRATA_CALAMARES_BUILD_OK`, ou o seed já produzido pela mesma fila. A combinação aprovada é `MAKEOPTS=-j14` com `--jobs=1` do Portage. O Target Zen 3 entra da ISO original autenticada.

Em 13/12/2026, a VM instalou os seis binários autenticados e exportou `calamares-3.4.2-r2-1.gpkg.tar`. O SHA-256 do pacote pendente de assinatura é `fcb7bd4dd7f48e629e6ff3a5e7686d2575bf111d27a7ad0ee04c57d163471acd`. A exportação conferiu com o manifesto da VM e com BLAKE2b e SHA-512 do GPKG. A cópia para transporte fica em `calamares-r2-compilado`.

## Reabrir a sessão privada de assinatura

Use uma estação Linux confiável e um terminal root. A opção `--signing-shell` restaura seletivamente a chave GPG original e autentica uma nova assinatura antes de abrir o shell. O GnuPG recebe as senhas pelo Pinentry. A sessão monta um tmpfs privado com `noswap` e descarta o conteúdo quando você sai com `exit`. [Configuração do agente GnuPG](https://www.gnupg.org/documentation/manuals/gnupg/Agent-Options.html)

```bash
export BUILD_ROOT=/var/lib/prata-build PRATA_RECOVERED_ISOS="$INSUMOS"
read -er -p 'Diretório produzido pelo build do Calamares r2: ' PRATA_CALAMARES_UNSIGNED_SEED
PRATA_CALAMARES_UNSIGNED_SEED=$(realpath -e -- "$PRATA_CALAMARES_UNSIGNED_SEED")
export PRATA_CALAMARES_UNSIGNED_SEED
read -er -p 'Caminho do PrataOS.tar.zst.gpg original: ' backup
bash build/test-release-signing-linux.sh "$backup" "$INSUMOS/release.gpg" --signing-shell
```

No shell de assinatura, assine o GPKG e o manifesto com a chave primária original. A ferramenta `gpkg-sign` verifica a estrutura do pacote e cria as assinaturas internas. O auxiliar valida os hashes da saída compilada antes da assinatura e grava os arquivos assinados em um diretório novo. O Portage da Live exige a assinatura interna da release ao importar o seed. [gpkg-sign do Gentoo](https://github.com/gentoo/portage/blob/master/bin/gpkg-sign)

```bash
set -euo pipefail
release_fp=B1255EF273E6A0F233F08B7EC0030E9C3EC07340
ring="$PRATA_RECOVERED_ISOS/release.gpg"
PRATA_INSTALLER_LIVE_SEED=$(mktemp -d "$BUILD_ROOT/calamares-r2-assinado.XXXXXXXX")
export PRATA_INSTALLER_LIVE_SEED
bash build/sign-recovered-calamares.sh "$PRATA_CALAMARES_UNSIGNED_SEED" "$ring" "$PRATA_INSTALLER_LIVE_SEED"
```

## Substituir somente a identidade EFI

Provisione uma única identidade EFI nova na sessão autorizada e reutilize-a nos próximos empacotamentos. Preserve o certificado de módulos original. Mantenha a chave EFI em PEM apenas no tmpfs, faça duas cópias cifradas em mídias offline separadas e confirme que ambas podem ser restauradas antes de usá-la na candidata. O exemplo cria e verifica a primeira cópia. Repita a cópia e a conferência do manifesto assinado na segunda mídia. [OpenSSL](https://docs.openssl.org/3.5/man1/openssl-req/)

```bash
set -euo pipefail
umask 077
read -er -p 'Diretório privado da mídia offline para backup EFI: ' backup_base
efi_backup=$(mktemp -d "$backup_base/prata-efi.XXXXXXXX")
[[ ! -e $PRATA_SIGNING_DIR/efi.key && ! -e $PRATA_SIGNING_DIR/efi.pem ]]
openssl req -new -x509 -newkey rsa:3072 -sha256 -days 1095 -noenc \
  -subj '/CN=PrataOS UEFI/' -keyout "$PRATA_SIGNING_DIR/efi.key" -out "$PRATA_SIGNING_DIR/efi.pem"
install -m 0644 "$PRATA_SIGNING_DIR/efi.pem" "$efi_backup/efi.pem"
gpg --no-options --no-symkey-cache --symmetric --cipher-algo AES256 \
  --output "$efi_backup/efi.key.gpg" "$PRATA_SIGNING_DIR/efi.key"
(
  cd "$efi_backup"
  sha256sum -- efi.pem efi.key.gpg > SHA256SUMS
  gpg --no-options --local-user "$release_fp!" --detach-sign SHA256SUMS
  gpgv --keyring "$ring" SHA256SUMS.sig SHA256SUMS
  sha256sum --strict -c SHA256SUMS
)
gpg --no-options --no-symkey-cache --output "$PRATA_SIGNING_DIR/efi-check.key" --decrypt "$efi_backup/efi.key.gpg"
cmp "$PRATA_SIGNING_DIR/efi.key" "$PRATA_SIGNING_DIR/efi-check.key"
rm -- "$PRATA_SIGNING_DIR/efi-check.key"
openssl x509 -in "$PRATA_SIGNING_DIR/efi.pem" -noout -fingerprint -sha256
```

Em outra sessão, valide `SHA256SUMS.sig` e os dois hashes no backup existente. Restaure `efi.key.gpg` com `gpg --no-options --no-symkey-cache --output "$PRATA_SIGNING_DIR/efi.key" --decrypt` e copie `efi.pem` com `install -m 0644`. A receita confere se a chave corresponde ao certificado. Mantenha a mídia offline de backup desconectada durante o restante do build. A adição do certificado público EFI a `db` aplica-se primeiro a cópias de firmware das VMs. A autorização para mudanças no firmware físico é separada. [Gestão de chaves UEFI da Microsoft](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/windows-secure-boot-key-creation-and-management-guidance?view=windows-11)

## Reempacotar e homologar as mídias

Em um Gentoo autorizado, use um `BUILD_ROOT` Btrfs `root:0700`. O diretório `PRATA_RECOVERED_ISOS` contém as ISOs Live/Recovery originais, `original-efi.pem` e `release.gpg`. A receita fixa os SHA-256 das duas ISOs, o fingerprint EFI e o fingerprint GPG. Verifica ainda as UKIs de origem, dm-verity e o Target assinado de dentro da Live. A cópia de trabalho fica separada dos insumos. A opção requer uma tentativa nova.

No shell de assinatura, escreva os caminhos da sessão no ambiente privado. O reempacotador verifica os hashes de K0, K3 e NVIDIA preservados, atualiza as assinaturas PE e assina os manifestos do Target e da candidata com a identidade GPG original.

```bash
PRIVATE_ENV="$PRATA_SIGNING_DIR/build.env"
(
  umask 077
  printf 'RELEASE_GNUPGHOME=%q\n' "$RELEASE_GNUPGHOME"
  printf 'SB_EFI_KEY=%q\n' "$PRATA_SIGNING_DIR/efi.key"
  printf 'SB_EFI_CERT=%q\n' "$PRATA_SIGNING_DIR/efi.pem"
) > "$PRIVATE_ENV"
bash build/repack-live-installer.sh fc47a513f623.RIUBwCTb "$PRIVATE_ENV"
```

Depois do marcador `REPACK_INSTALADOR=OK`, use os hashes da candidata para ambos os hipervisores. Prepare os arquivos OVMF descartáveis só na janela autorizada, pois o roteiro gera certificados efêmeros para os controles de QA. Informe `TOOLS_ROOT` quando `sbverify` vier do bundle autenticado. Os testes físicos começam após aprovação das duas matrizes. [Matriz Calamares](qa-calamares.md) · [VMware e Fanxiang](retomada-fanxiang.md)

```bash
bash tests/personal/candidate-vm-qa.sh prepare fc47a513f623.RIUBwCTb "${TOOLS_ROOT:-}" "$CANDIDATE"
```
