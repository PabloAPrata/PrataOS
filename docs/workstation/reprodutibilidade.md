# Reconstrução de uma candidata Personal Performance

A referência histórica é o RUN `fc47a513f623.RIUBwCTb`, aberto no commit `fc47a513f6230fceab25d775d9bbafe55edc72f2` com o snapshot Gentoo `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`. O candidato foi concluído com intervenções registradas em [proveniência](proveniencia.md). Um RUN futuro tem outro commit e identificador e deve produzir suas próprias evidências.

Para a instalação atual, use o [reempacotamento da Live UEFI](recuperar-ambiente.md#live-uefi-para-homologação-da-instalação), que reaproveita o Target e o Calamares já instalados. Os procedimentos de reconstrução integral abaixo registram o perfil do RUN histórico e servem para reproduzir aquela configuração.

## O que pode ser comparado

| Critério | Evidência exigida | Estado |
| --- | --- | --- |
| Inventário instalado | CPV, SLOT, USE e ABI_X86 por árvore. Para paridade interna, comparar também BUILD_ID, BUILD_TIME e flags registradas no Target e no Replay | O operador registrou paridade integral dos 811 pacotes no RUN histórico. A receita nova produz TSVs próprios e pode comparar com os inventários assinados de referência. A segunda reconstrução está pendente. |
| Equivalência funcional | Mesma política de firmware/boot, Kconfig efetivo e flags previstas. Boot Live/Recovery, rejeição de imagem alterada, dm-verity, instalação Calamares e boot K3/K0 via rEFInd; depois gates físicos | O operador confirmou a geração e os testes estáticos da candidata histórica. A matriz em VM e a segunda construção ficam pendentes até seus relatórios. |
| Identidade byte a byte | Dois builds independentes, comparação das somas dos artefatos e explicação de qualquer diferença | Pendente. O kernel inclui o sufixo do commit e do RUN. Timestamps, BUILD_ID/BUILD_TIME do Portage, paths de build, ordenação/metadados de tar e SquashFS, GPG/CMS, GUIDs de mídia/ESP e salt dm-verity podem variar. Assinaturas e release do kernel podem diferir legitimamente entre candidatas. |

Os TSVs descrevem metadados que o Portage realmente registrou. Campos vazios não provam flags efetivas. Partes intencionalmente genéricas incluem as mídias, K0, as exceções de `config/portage/package.env/personal` e limites impostos por ebuilds. Audite as exceções junto às flags do compilador; não deduza otimização pelo CPV isolado.

## Insumos para arquivar antes da próxima construção

- Checkout limpo no SHA exato, Stage 3 AMD64 systemd/glibc multilib, arquivo `.asc` e keyring público Gentoo. A assinatura do Stage 3 tem fingerprint fixado no preflight. A imagem usada no build de origem foi `stage3-amd64-systemd-20261129T170102Z.tar.xz`. Arquive o arquivo original e compare o hash com a candidata assinada. Uma Stage 3 posterior muda o ambiente inicial.
- Cópia integral e autenticada da árvore Gentoo no snapshot fixado, incluindo metadados e links do repositório. O preflight verifica o identificador e calcula o hash dos arquivos regulares. O hash local não substitui a verificação da origem. Preserve a árvore ou o snapshot assinado quando os mirrors rotacionarem.
- Arquivos K0/K1/K2 e hashes de `manifests/fase-04-kernels-sha256.txt`, fontes privadas autorizadas NVIDIA 620.85.02, distfiles da fila aprovada, chaves públicas e pacote autenticado do host EFI. Guarde os Manifest dos ebuilds junto da árvore Gentoo. A disponibilidade futura desses downloads e da licença NVIDIA precisa ser testada.
- Preservar os GPKGs exatos separados por árvore, manifesto SHA-256 e assinatura, inventários, `build.txt`, queue plans, `inputs.sha256`, `kernel.txt`, Kconfig e logs de exceções. Não guarde caches ou os binários no Git; mantenha backup externo controlado, incluindo os resultados de QA. O Target publicado contém cache binário; os caches Live/Recovery ficam no RUN, em `package-cache`, e exigem backup separado.
- O preflight registra versões de GCC, ld, pahole, zstd e squashfs-tools e o host efetivo. Guarde também a VDB/lista de ferramentas do host e a versão de Dracut, glibc, OpenSSL, ukify, sbsigntools, veritysetup, xorriso, QEMU e OVMF. O K3 usa GCC/binutils do host, enquanto a toolchain de userspace vem do Target. Versões iguais de ebuild não garantem o mesmo host nem o mesmo artefato.

Para gerar bundles a partir de uma candidata e das raízes correspondentes, execute como root com o `BUILD_ROOT` privado:

```bash
bash build/export-personal-seeds.sh "$RUN" "$PRATA_BINPKG_TRUST" "$RELEASE_GNUPGHOME"
```

O exportador autentica a release, seleciona GPKGs pelas instâncias instaladas, valida assinaturas oficiais quando vêm de cache Gentoo e assina o manifesto local. Guarde `selection.log`, `inventory.tsv` e `sem-binario.txt`. Uma lacuna exige distfiles para a fila residual ou outro GPKG autenticado com os mesmos metadados. Não substitua variantes pelo mesmo CPV sem conferir USE, ABI e flags. Para distfiles offline, prepare um diretório com arquivos regulares, `SHA256SUMS` no formato `./nome`, e assinatura destacada feita pela chave de release. O Portage ainda verifica os Manifest do snapshot.

### Arquivo autenticado para recuperação

Execute no host nativo como root, com a chave GPG da release disponível só para assinar. Indique um destino externo privado root:0700 com espaço para a cópia. O comando usa os bundles GPKG já autenticados e o diretório de ferramentas EFI da preparação original:

```bash
export BUILD_ROOT=/caminho/privado/btrfs
bash build/archive-personal-inputs.sh "$RUN" "$BACKUP_DIR" "$SEED_ROOT" \
    "$TOOLS_ROOT" "$RELEASE_GNUPGHOME" "$DISTFILES_REQUIRED"
```

O último argumento é opcional. Passe a lista de distfiles obrigatórios da fila aprovada, um nome por linha, para que qualquer lacuna interrompa a publicação. Sem essa lista, o arquivo conserva os distfiles encontrados com SHA-512 nos Manifest do snapshot e do overlay do commit original, mas a cobertura da fila fica pendente. Leia `distfiles-audit.log` e `seeds/*/sem-binario.txt`. O procedimento não baixa fontes e não grava no RUN ou na candidata.

A cópia inclui Stage 3 e sua assinatura, K0/K1/K2, certificados públicos, snapshot Gentoo, GPKGs das três árvores, distfiles com manifesto próprio e o pacote EFI com sua cadeia de evidência. O recibo das ferramentas EFI é local. Os binários rEFInd e systemd-stub são também comparados aos insumos da candidata assinada. As chaves privadas e o GNUPGHOME do assinador ficam fora do arquivo. O destino definitivo `prata-inputs-<RUN>` só é publicado após verificar a assinatura e todos os hashes da cópia.

Em outro host, confirme a cópia com uma chave pública e um fingerprint obtidos fora do próprio arquivo:

```bash
bash build/verify-personal-archive.sh "$ARCHIVE" "$CHAVE_PUBLICA" "$FINGERPRINT"
```

Depois de `ARCHIVE_VERIFICADO`, extraia `gentoo.tar.zst` em um diretório novo e use-o como `GENTOO_REPO`. Use `inputs/stage3` como `STAGE3`, `inputs/` como `KERNEL_ARCHIVES`, `seeds/{target,live,recovery}` como bundles de reuso e `distfiles/` como `PRATA_DISTFILES_BUNDLE`. Acrescente `efi-tools/bin` ao PATH e aponte rEFInd e systemd-stub para os binários arquivados. Forneça o diretório autenticado como `PRATA_REFERENCE_ARCHIVE` em lugar de `PRATA_REFERENCE_CANDIDATE`. O arquivo mantém os inventários e o world autenticados da candidata sem copiar as ISOs. A base pública de confiança do Portage e o material privado de assinatura continuam insumos externos.

## Novo RUN e filas aprovadas

No host Gentoo AMD64 nativo, use root, namespaces de montagem/IPC/PID/rede, Btrfs privado root:0700 e 180 GiB livres no preflight mais os limites de retenção dos pontos de retomada. A margem entre fases é 40 GiB. Para repetir a configuração da workstation, verifique a swap de 32 GiB, CPU Zen 3 e espaço para os reflinks. Use sessão tmux e a mesma política de licença. A lista mínima executável fica no preflight. O modo legado GRUB/Catalyst ainda depende do helper do Catalyst e das ferramentas GRUB correspondentes.

Carregue um arquivo externo root:0600 com os valores descritos no [README](../../README.md) e em [Secure Boot](secure-boot.md). Aponte os binários autenticados e a candidata de referência em caminhos escolhidos pelo operador:

```bash
export COMMIT=$(git rev-parse HEAD)
export SECURE_BOOT=signed NVIDIA_LICENSE=private K3_EXPERIMENT=baseline
export PRATA_REFERENCE_CANDIDATE="$BUILD_ROOT/candidates/$REFERENCE_RUN"
export PRATA_BINPKG_TRUST=/caminho/privado/confianca-publica-gentoo
export SB_REUSE_CANDIDATE="$SEED_ROOT/target" SB_REUSE_LIVE="$SEED_ROOT/live" SB_REUSE_RECOVERY="$SEED_ROOT/recovery"
# Para ensaio completamente sem rede, com bundle abastecido:
export PRATA_NETWORK_POLICY=offline PRATA_DISTFILES_BUNDLE=/caminho/privado/distfiles-assinados
make preflight
export RUN=IDENTIFICADOR_EMITIDO_PELO_PREFLIGHT
make rootfs plan-packages
```

O preflight pode conferir Stage 3, snapshot, K0/K1/K2, flags de CPU, políticas, certificados e PE/COFF de entrada contra a candidata assinada. Em caso de rotação de chaves, documente o novo perfil de confiança e use uma nova referência. O plano instala somente a confiança pública na raiz, confirma o UID/GID efetivo do GnuPG do Portage, aplica moves com PKGDIR descartável, importa GPKGs autenticados e cria o índice local. Compare as quatro filas de `logs/plan-*.log`, incluindo a sobreposição toolchain/Target, antes de começar. A fila de fontes efetiva precisa caber nas operações via ebuild previstas. O merge usa `--jobs=1`, `MAKEOPTS=-j14` e `LC_ALL=C.UTF-8` disponível na própria raiz. Target/Replay conservam Zen 3, enquanto Live/Recovery usam perfis genéricos. `fetch` permite rede só no download de fontes para Portage e mantém os merges offline. O modo offline exige que todos os insumos já estejam no host.

Quando há referência autenticada, a fila Target inclui os CPVs exatos do inventário, inclusive os herdados, e conserva o arquivo world da SquashFS de referência. Use `PRATA_EXTRA_TARGET_ATOMS` no preflight para trazer CPVs adicionais aprovados, um átomo exato por linha (por exemplo, a seleção de dependências da referência que ficou fora de @world). Ao trocar essa lista ou a configuração de USE, abra um novo RUN e simule novamente. A receita não inventa o fechamento do inventário histórico. Ela para se o Replay não conseguir obter a instância exata ou se o inventário de referência divergir. A seleção histórica de GPKGs precisa ser exportada do RUN ou recuperada do backup e revisada antes do segundo build.

Após a autorização de duração:

```bash
make packages kernel stage4 iso test RUN="$RUN"
make release RUN="$RUN"
```

Para examinar só uma falha, consulte `logs/<fase>.log`. No mesmo commit e RUN, use `make <fase> RUN="$RUN" PRATA_RETRY_PHASE=<fase>` após diagnosticar a causa. O Portage preserva operações completas por árvore/subfase. A retomada de uma operação interrompida restaura a raiz anterior àquela subfase e pode refazer operações parciais. Kbuild e NVIDIA usam recibos de hashes independentes, e um payload já validado é reaproveitado. Stage4/ISO preservam por reflink a entrada da fase e movem a tentativa anterior para evidência. Preflight/rootfs ou um plano interrompido exigem RUN novo. Não edite marcadores ou troque o SHA fixado no meio do build.

`test` valida estaticamente e `release` publica o candidato local. [Auditoria Stage4 e matriz QEMU/OVMF](qa-candidato.md) criam evidência à parte. O comando de relatório da VM não substitui o [QA físico e o relatório assinado de promoção](qa.md). Nenhuma reconstrução ou VM longa foi iniciada nesta consolidação.
