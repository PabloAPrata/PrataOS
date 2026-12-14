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
| Assinatura | Identidade GPG da release e evidências de integridade dos insumos. Preserve as assinaturas dos módulos recuperados |
| Bundle, patches e configurações | Comparação com o Git e procedência das alterações incorporadas |

O relatório de reuso registra contagens, versões e lacunas. Mantenha arquivos sensíveis e logs privados fora do Git. Consulte a [auditoria residual](auditoria-residual.md) e a [reprodutibilidade](reprodutibilidade.md).

## Restabelecer a construção

Use um host Gentoo AMD64 nativo separado do Windows. Se a construção for feita na workstation, apresente para aprovação o disco dedicado identificado, a mídia autenticada, a proteção do Windows e a previsão de indisponibilidade. A instalação e mudanças de partição exigem autorização própria.

Em checkout separado, confirme Btrfs privado root:0700, os limites de espaço da [receita](reprodutibilidade.md), `/dev/kvm`, QEMU, OVMF e GnuPG. Use os insumos autenticados em `make plan-packages`. Apresente a fila residual e a estimativa por fase antes de compilar ou reconstruir imagens. Nas compilações autorizadas, use `MAKEOPTS="-j14"` e Portage `--jobs=1`.

O Calamares `3.4.2-r2::prata-desktop` mantém as fontes e os patches Gentoo e inclui o patch PrataOS. A Live recuperada já contém o pacote e suas dependências.

## Live UEFI para homologação da instalação

A Live testada é `prata-personal-live.iso`, com 7.194.755.072 bytes e SHA-256 `c8a705b078b30892098ef12d07111a085a00b4f7fd02f11a54f9366d61419785`. Em 13/12/2026, ela concluiu a instalação em disco vazio e abriu o GNOME no QEMU/OVMF, com a ISO como pendrive virtual, e no VMware, com a ISO como DVD virtual. O primeiro boot foi feito com a mídia desconectada. [Matriz de instalação](qa-calamares.md)

| Referência | Valor |
| --- | --- |
| Revisão pública da receita | `97674da2c2db0ad7c5e374986a1c5d126efc0ba6`, com a mesma árvore do commit local `bdde3d5b67958359456919431fc4959c2eedc231` usado na VM |
| RUN de origem | `fc47a513f623.RIUBwCTb` |
| SHA-256 do manifesto assinado da candidata-base | `802b69532f4a6179c292792157cf87e0dfd13c41518f4cfe35403e76231b6092` |
| SHA-256 da Live da candidata-base | `75adf7cd28d007fa50c16d2559de1eed01cf96a5495c6a7529a6fb122d5abf7d` |
| SHA-256 do Target reaproveitado | `31f2cd065e118107edcee6c2c8d77378b853fff15893350cf77e1e52c0de0cd6` |
| SHA-256 da Recovery reaproveitada | `2055b5351b947497d60730782ceba4ea1a949e5b13489904e538d96a25592209` |

Use Bash como root na VM Gentoo de construção. O `BUILD_ROOT` deve estar em Btrfs e pertencer a root com modo `0700`. Restaure o diretório completo `prata-installer-repack.Jqn5ufJT/candidate` dentro dele, incluindo `SHA256SUMS`, `SHA256SUMS.sig` e todos os arquivos do manifesto. O reempacotador exige o formato `prata-installer-repack.XXXXXXXX/candidate`, com o diretório pai também em modo `0700`. Restaure em `/work/originais` o `release.gpg` público de referência, identificado separadamente da cópia da candidata-base. O script verifica o manifesto com essa chave e confere os arquivos antes de gerar a nova Live.

Use o checkout limpo da revisão pública da tabela. A execução registrada carregou as ferramentas complementares em `/opt/prata-tools` a partir da imagem local `inputs.iso`. O log registra Git 2.56.1, xorriso 1.5.8.pl02, mtools 4.0.49 e ukify 261.2. Guarde essa imagem, o bundle da receita e os registros de construção e exportação junto com a candidata-base. A restauração desse ambiente a partir de uma VM nova ainda precisa ser documentada e validada de ponta a ponta.

```bash
export BUILD_ROOT=/work/build
export PRATA_RECOVERED_ISOS=/work/originais
export PRATA_SIGNED_LIVE_CONFIG_SOURCE="$BUILD_ROOT/prata-installer-repack.Jqn5ufJT/candidate"
export PRATA_REPACK_EFI=uefi
bash build/repack-live-installer.sh fc47a513f623.RIUBwCTb --qa
```

O marcador `REPACK_QA=OK` indica onde encontrar `qa-candidate` e seu manifesto SHA-256 local. A Live usa UEFI com Secure Boot desativado e exige dm-verity e autenticação GPG do Target. Use o `PRIVATE_ENV` de release no lugar de `--qa` para assinar o manifesto GPG de uma nova candidata.

Para repetir o teste com os mesmos bytes, use o arquivo exportado e compare seu SHA-256 com o da Live testada. Um novo reempacotamento recria o SquashFS, os dados de verificação dm-verity e a imagem FAT da ESP sem fixar todos os valores que afetam o SHA-256 final. Valide a saída pelo próprio manifesto e repita a instalação e o primeiro boot para comprovar equivalência funcional.
