# Preservar a reconstrução do PrataOS antes de apagar os SSDs

Este roteiro tem escopo exclusivo do projeto. Jogos, arquivos pessoais, clones de partições e backups integrais ficam fora. A autorização de formatação depende das evidências abaixo, incluindo uma cópia privada ainda acessível após a perda simultânea dos SSDs.

## Código e procedência

- A `master` em `5b5fa0f` contém a trilha consolidada em `cb48e50` e as correções históricas de Portage, Clang, paridade Target/Replay, Kconfig, NVIDIA, UTF-8, Dracut e dm-verity. Os commits `fc47a51` e `a26cc11` são ancestrais da master. Conserve os SHAs para recuperar os checkouts de origem. O RUN `fc47a513f623.RIUBwCTb` continua associado ao seu commit histórico.
- As correções recentes do Calamares, Ventoy Normal, leitura da UKI e retomada estão em `codex/live-installer-qa` a partir de `874f39a`. Para a revisão com esse instalador, use essa branch e o commit que a proveniência da candidata fixar. O procedimento de backup está em `codex/preformat-backup`.
- Além das branches, a auditoria encontrou `stash@{0}` (`f96e804`), o WIP sem branch `b6b0846` e `.cache/secure-boot-ops`. O WIP e os scripts posteriores foram preservados no complemento descrito abaixo. Confira se o stash e os objetos antigos estão presentes no backup anterior antes de fazer uma cópia adicional. Antes de publicar qualquer material local, revise seu conteúdo. Os diretórios `__pycache__` são descartáveis. Descubra blobs não referenciados com `git fsck --full`. Compare seus IDs com objetos alcançáveis ou com o backup Git antes de decidir preservar ou descartar.
- Confira refs reais com `git ls-remote --heads --tags origin`. Compare a ascendência dos commits usados pelos RUNs. Para confirmar o stash e o WIP em um Git restaurado, use `git cat-file -e <SHA>^{commit}`. Se faltarem, inclua seus refs e objetos em um bundle privado, criando refs apenas num repositório bare temporário e verificando com `git bundle verify`. Conserve também a lista de branches e versões correspondentes aos worktrees.

A [receita reproduzível](reprodutibilidade.md), a [proveniência](proveniencia.md), o [procedimento de Secure Boot](secure-boot.md) e o roteiro nativo da branch do instalador documentam as correções. Isso permite preparar um checkout limpo e seus insumos. Uma construção limpa repetida e a equivalência binária permanecem sem comprovação. A recuperação dos binários existentes reduz a necessidade de reconstruir.

## Complemento local já gravado

O diretório `PrataOS-complemento-local-20261211` no Toshiba contém `prata-local.tar` (409.600 bytes). O SHA-256 conferido após a gravação foi `857d59a2da7de27152c10b62b276cd3ec763e7489d452739dd29515453fc06be`. A seleção incluiu o WIP `b6b0846`, criado após o backup anterior, e 45 arquivos operacionais com modificação posterior à data desse backup e conteúdo ausente dos refs publicados. Foram conferidos os hashes dos membros após a extração de ensaio. O bundle restaurou o SHA do WIP a partir da base publicada `a26cc11`.

Após verificar e extrair o TAR num diretório privado, restaure esse ref fora das branches de desenvolvimento:

```bash
git bundle verify "$restaurado/wip-local.bundle"
git fetch "$restaurado/wip-local.bundle" \
    refs/prata-local/wip-b6b0846:refs/prata-local/wip-b6b0846
```

O complemento é apenas código e operações. GPKGs, ISOs, kernels, material de assinatura e arquivos pessoais não fazem parte dele. A presença do stash antigo `f96e804` na cópia anterior ainda precisa ser conferida.

## Insumos indispensáveis fora do Git

| Grupo | Prova exigida |
| --- | --- |
| Stage3 original com assinatura, chaveiro Gentoo, snapshot Gentoo fixado e distfiles | Manifesto autenticado e cobertura da fila real de distfiles, incluindo as fontes privadas NVIDIA no escopo da licença. |
| GPKGs Target/Replay Zen 3, Live/Recovery genéricos e toolchain | Manifestos e instâncias correspondentes aos inventários finais. Um GPKG com o mesmo CPV não prova igualdade de USE, ABI, BUILD_ID ou flags. Use os caches finais do RUN além das seeds se elas não cobrirem as variantes posteriores. |
| K0, K3, módulos NVIDIA, Stage4 Target e initramfs | Candidata assinada, lista e hashes dos artefatos e cópia de `kernel/` ou do payload K3 correspondente. Guarde os arquivos K0/K1/K2 usados como insumos. |
| ISOs e configuração EFI | Candidata-base e `prata-installer-repack.tmRwhKrE/candidate`, respectivas assinaturas e hashes, certificados públicos e bundle EFI autenticado com stub, rEFInd e ferramentas. |
| Identidades privadas | Confira os bytes e o SHA-256 de `signing-keys.tar.gpg`, o par EFI/NVIDIA no procedimento de recuperação e a capacidade de recuperar e usar a chave GPG privada da release. `release.gpg` contém a parte pública. Preserve uma cópia cifrada independente da chave GPG, se o backup anterior só guardar a parte pública. |
| Evidência e retomada | `logs/`, inventários do Target/Replay e mídias, planos aprovados, `inputs.sha256`, configuração efetiva, proveniência, QA e scripts operacionais ainda relevantes. As tentativas incompletas e raízes efêmeras só entram se carregarem evidência única ou dados necessários para recuperação. |

O [arquivo seletivo autenticado](reprodutibilidade.md#arquivo-autenticado-para-recuperação) reaproveita `archive-personal-inputs.sh` para Stage3, snapshot, distfiles, GPKGs e ferramentas EFI. Ele não substitui a cópia das ISOs e do K3 pronto nem o backup das identidades privadas. Um manifesto válido confirma os arquivos incluídos. Use a lista de distfiles obrigatórios e o inventário final para comprovar cobertura.

## Conferência nativa do Toshiba

Primeiro, rode somente o inventário. O comando monta a partição PrataOS-Build em namespace privado com `ro,rescue=nologreplay` e lê o diretório anterior do Toshiba. `--verify` acrescenta releitura das somas assinadas dos conjuntos identificados. Aguarde autorização se a releitura completa exigir uma janela longa.

```bash
cd /home/pabloap/Projects/PrataOS/.cache/preformat-backup
sudo bash build/audit-rebuild-backup.sh /dev/nvme0n1p5 \
    '/run/media/pabloap/HD Pablo/PrataOS-20261210-144614'
```

Confirme os modelos antes de repetir em outro boot, pois os dispositivos podem receber nomes diferentes. Se o backup anterior tiver apenas arquivos cifrados, abra-os pelo procedimento de restauração original numa área privada, confirme a integridade e compare seu conteúdo com a tabela. A listagem de nomes não autentica um arquivo cifrado nem prova a presença das chaves.

Para o complemento, só copie grupos ausentes ou arquivos cujo conteúdo autenticado não esteja coberto. Faça um manifesto de cobertura do backup anterior e outro do complemento, com os caminhos de origem, SHA-256 e o conjunto que cobre cada lacuna. Use cifra autenticada para qualquer material privado ou operacional sensível. Os arquivos que precisarem conservar modos, ACLs, atributos ou links podem usar o [fluxo TAR/PAX cifrado](backup-antes-da-instalacao.md) sobre uma árvore de staging composta somente pelos itens faltantes. No caso de um conjunto assinado, preserve o manifesto e a assinatura originais e documente onde se encontram os seus membros já arquivados. Guarde uma cópia independente do fingerprint da release e meios de recuperação das passfrases. Verifique o complemento, relacione o conjunto combinado e faça um ensaio de restauração antes de liberar a formatação.
