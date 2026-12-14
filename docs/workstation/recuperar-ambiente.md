# Recuperar os insumos a partir do Windows 11

Use o complemento local e o backup cifrado como insumos de auditoria. O Gentoo antigo deixou de estar disponível. O procedimento começa pela leitura dos arquivos preservados e pode ser executado antes de definir o destino da nova instalação.

## Conferir e listar

1. Preserve os originais em `Insumos`. Compare o backup e o complemento com os respectivos `SHA256SUMS`. Esses manifestos conferem a integridade das cópias. A autenticação dos artefatos exige as assinaturas originais.
2. Verifique o manifesto interno do complemento. Importe `wip-local.bundle` em um checkout isolado que contenha `a26cc11`. Rode `git bundle verify` e compare os commits locais `de45961` e `b6b0846` com a branch de QA. As mudanças em K3 e assinatura já estão nessa linha. Preserve os scripts operacionais como referência.
3. Liste o backup em diretório privado fora do checkout. A lista pode conter nomes sensíveis. Digite a senha apenas no prompt local, mantendo-a fora da linha de comando, do Git e dos relatórios.

No Windows 11, rode no PowerShell aberto na pasta do checkout. Use o GnuPG do Git for Windows ou o executável nativo do Gpg4win.

```powershell
$archive = 'C:\Users\pablo\Projects\Insumos\PrataOS-20261210-144614\PrataOS.tar.zst.gpg'
$gpg = 'C:\Program Files\Git\usr\bin\gpg.exe'
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\build\audit-backup-windows.ps1 `
    -Archive $archive -Gpg $gpg -InventoryDirectory $env:TEMP -AskInConsole
```

O script verifica o SHA-256 cifrado, transmite os bytes de GnuPG ao tar e grava `inventario.txt` após confirmar a decifragem. O PowerShell 5.1 recebe apenas a senha mascarada e o caminho da lista. Os processos trocam dados por um canal binário.

Em Linux temporário, disponibilize a origem somente leitura e use Bash, GnuPG com pinentry, Zstandard e GNU tar. Verifique antes o `SHA256SUMS`. Defina `BACKUP` com o caminho do arquivo e mantenha a listagem na área privada.

```bash
umask 077
set -euo pipefail
audit=$(mktemp -d)
gpg --no-symkey-cache --decrypt -- "$BACKUP" |
    zstd -dc |
    tar --list --ignore-zeros --file=- > "$audit/inventario.partial"
mv -- "$audit/inventario.partial" "$audit/inventario.txt"
```

## Inventário de reutilização

Registre cada componente com versão, tamanho, SHA-256, origem e evidência de autenticação. Extraia somente membros necessários em um diretório Linux novo e privado, depois de validar caminhos, tipos e destinos de links.

| Insumo | Evidência mínima |
| --- | --- |
| Stage 3, snapshot e distfiles | Assinatura do Stage 3, origem do snapshot fixado e hashes do Portage |
| GPKGs | Manifesto assinado, CPV, USE, ABI_X86 e flags para Target/Replay Zen 3 ou Live/Recovery genéricos |
| K0, K3 e NVIDIA | Kernelrelease, Kconfig, assinaturas, vermagic, build correspondente e licença |
| Target, Stage 4, ISOs e UKIs | Manifesto GPG, hashes, assinatura EFI e verificação dm-verity |
| Assinatura | Presença das identidades originais EFI, módulos e GPG. Compare os certificados e valide os pares em ambiente privado |
| Bundle, patches e configurações | Comparação com o Git e procedência das alterações incorporadas |

O relatório de reuso registra contagens, versões e lacunas. Mantenha arquivos sensíveis e logs privados fora do Git. Consulte a [auditoria residual](auditoria-residual.md), a [reprodutibilidade](reprodutibilidade.md) e o [Secure Boot](secure-boot.md).

## Restabelecer a construção

Use um host Gentoo AMD64 nativo separado do Windows. Se a construção for feita na workstation, apresente para aprovação o disco dedicado identificado, a mídia autenticada, a proteção do Windows e a previsão de indisponibilidade. A instalação e mudanças de partição exigem autorização própria.

Em checkout separado, confirme Btrfs privado root:0700, os limites de espaço da [receita](reprodutibilidade.md), `/dev/kvm`, QEMU, OVMF Secure Boot, `swtpm`, GnuPG e ferramentas EFI. Use os insumos autenticados em `make plan-packages`. Apresente a fila residual e a estimativa por fase antes de compilar ou reconstruir imagens. Nas compilações autorizadas, use `MAKEOPTS="-j14"` e Portage `--jobs=1`.

O Calamares `3.4.2-r2::prata-desktop` mantém as fontes e os patches Gentoo e inclui o patch PrataOS. Para reempacotar a candidata assinada, informe em `PRATA_INSTALLER_LIVE_SEED` um bundle autenticado no formato de `SB_REUSE_LIVE`, com Calamares r2, `efibootmgr` e dependências faltantes. O reempacotamento usa `--usepkgonly` offline e reaproveita o Target e o K0. Uma lacuna interrompe a preparação antes de compilar.

## Live UEFI para homologação da instalação

Use a VM Gentoo de construção com `BUILD_ROOT` privado e o checkout limpo. A candidata assinada anterior fornece o Calamares já instalado, o Target, a Recovery e os kernels preservados. O diretório de origem fornece o chaveiro público `release.gpg` da release.

```bash
export PRATA_RECOVERED_ISOS=/work/originais
export PRATA_SIGNED_LIVE_CONFIG_SOURCE=/work/build/prata-installer-repack.Jqn5ufJT/candidate
export PRATA_REPACK_EFI=uefi
bash build/repack-live-installer.sh fc47a513f623.RIUBwCTb --qa
```

O resultado em `qa-candidate` serve para instalação em VM e tem manifesto SHA-256 local. A Live é preparada para UEFI com Secure Boot desativado e continua exigindo dm-verity e autenticação GPG do Target. Use o `PRIVATE_ENV` de release no lugar de `--qa` para gerar o manifesto GPG de uma nova candidata. Esse modo usa apenas a identidade GPG. [Matriz de instalação](qa-calamares.md)
