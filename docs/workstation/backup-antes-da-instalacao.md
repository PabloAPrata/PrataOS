# Backup verificável do Fanxiang antes da instalação

## Inventário observado

| Local | Estado e cobertura |
| --- | --- |
| Toshiba MQ01ABD100 USB, dados `/dev/sda2` | NTFS `HD Pablo`, 459.540.836.352 bytes livres (428 GiB). O backup anterior `PrataOS-20261210-144614` está presente. Sua cobertura e seus hashes precisam de verificação antes de reaproveitar qualquer parte. |
| Fanxiang S660 2 TB, `/dev/nvme0n1p3` | Btrfs `PrataOS`, 127.152.283.648 bytes ocupados (118,4 GiB). Contém o sistema, o projeto e seus worktrees, arquivos pessoais, backups administrativos e o BUILD_ROOT original em `/var/tmp/prata-build`. A ocupação Btrfs em disco difere do tamanho lógico dos arquivos. |
| Fanxiang, `/dev/nvme0n1p5` | Btrfs `PrataOS-Build`, capacidade de 300,9 GiB. Estava desmontado na inspeção nativa. Medir ocupação e confirmar presença dos itens pedidos. |
| Fanxiang, `/dev/nvme0n1p2` | NTFS `Jogos`, capacidade de aproximadamente 1,3 TiB. É afetada pela futura formatação integral. Ocupação por clusters ainda desconhecida. |
| Fanxiang, `/dev/nvme0n1p4` e `p1` | ESP FAT de 1 GiB e partição reservada de 16 MiB. Preserve arquivos da ESP e o mapa GPT. |
| Kingston 500 GB e pendrive PrataOS | Dispositivos distintos do Fanxiang. Mantenha fora do processo de cópia e da futura formatação. |

O checkout contém a master, branches e worktrees de construção, Secure Boot, reprodutibilidade e instalador. O histórico local inclui `874f39a`, `a26cc11` e `fc47a51`. Preserve a árvore completa, incluindo `.git`, worktrees, reflogs, arquivos não rastreados e scripts operacionais ignorados. Um bundle Git adicional facilita a recuperação dos refs, mas não substitui a árvore completa.

Use o inventário nativo no estado atual, antes da cópia. Ele confirma modelo e tipo dos dois discos, lê a ocupação NTFS, monta o BUILD_ROOT somente para leitura em um namespace privado e consulta apenas presença e tamanhos. Nenhum volume é formatado, redimensionado ou gravado.

```bash
cd /home/pabloap/Projects/PrataOS/.cache/preformat-backup
sudo bash build/audit-preformat-backup.sh /dev/nvme0n1 '/run/media/pabloap/HD Pablo'
```

Se `ntfsinfo -m` recusar `Jogos`, a saída registra a recusa e `JOGOS_BYTES_ALOCADOS=INDETERMINADO`, e o inventário Btrfs prossegue. O script não monta nem repara a partição NTFS. Se a recusa indicar verificação pendente no Windows, a cobertura de `Jogos` fica pendente até nova leitura bem-sucedida. O tamanho total da partição informado pelo `lsblk` não é espaço ocupado.

O BUILD_ROOT é montado com `ro,rescue=nologreplay`. Se o kernel recusar essa montagem, o inventário para com diagnóstico. O arquivador recebe a origem já montada e valida as opções da montagem Btrfs antes de iniciar. [Opções Btrfs](https://btrfs.readthedocs.io/en/latest/ch-mount-options.html)

O inventário precisa confirmar `fc47a513f623.RIUBwCTb`, `prata-installer-repack.tmRwhKrE`, seeds e QA. Confira também os diretórios privados que contêm o backup cifrado das chaves EFI/NVIDIA e o chaveiro ou backup da chave GPG de release. Registre localmente a saída de `sfdisk --dump /dev/nvme0n1` para o mapa da GPT, depois de confirmar o modelo. Inclua a lista dos subvolumes dos dois Btrfs, UUIDs e opções de montagem na parte cifrada. Mantenha separados os registros de configuração física e os segredos.

## Decisão de capacidade e duração

Com 428 GiB livres, reserve 20 GiB de margem no Toshiba e planeje até cerca de **408 GiB** para os novos arquivos. Some os tamanhos lógicos das árvores Linux e os bytes alocados de `Jogos` se for preservar o volume integral. Conte dados repetidos ou reflinks como bytes distintos quando caírem em grupos TAR diferentes. Distfiles, GPKGs e ISOs já vêm comprimidos. Não conte com redução de tamanho para autorizar uma cópia que exceda o espaço livre.

A carga estimada para 250–400 GiB é de **3 a 8 horas**, incluindo escrita cifrada, releitura e comparação integrais e hashes. A taxa real do Toshiba pode variar. Os dois dispositivos USB de armazenamento negociavam 5 Gb/s no barramento. Essa é a taxa do link, não uma medição de throughput do HD.

Se o inventário exceder o orçamento, a cobertura inteira exige outro destino ou confirmação explícita dos dados que ficarão fora. `Jogos` fica pendente até sua ocupação ser conhecida. Preserve ao menos saves, documentos e mídia identificados pelo operador antes de considerar perder seus dados. Nenhuma decisão sobre exclusão decorre deste procedimento.

## Origem offline e conteúdo do backup

Execute no terminal nativo a partir de uma mídia Live/Recovery, após autorização e com processos de construção e homologação encerrados ou inativos. Confira novamente o mapa por **modelo**, pois os nomes de dispositivos podem mudar. Monte cada subvolume do Fanxiang em somente leitura e protegendo contra replay, usando `mount -t btrfs -o ro,rescue=nologreplay,nodev,nosuid,noexec,subvol=NOME`. Capture `@`, `@home`, `@cache`, `@log` e todo subvolume adicional no escopo, em grupos independentes. Mounts separados podem ficar sob um diretório privado em `/run` em namespace de montagem privado. Para a ESP, use VFAT somente leitura. Confirme com `findmnt` que as partições de origem não têm outra montagem gravável. Monte a partição de dados Toshiba com acesso exclusivo a root na sessão de backup, usando `uid=0,gid=0,umask=0077`. Prossiga somente se ela estiver saudável e gravável.

- **Sistema e pessoal.** Inclua `/etc`, `/root`, `/home`, perfis, worktrees e demais dados não descartáveis. O grupo `system-root` exclui apenas o swapfile temporário de 32 GiB documentado. Preserve os outros dados de `/var/tmp/prata-build`, inclusive o RUN original.
- **Construção e release.** Inclua toda a árvore do BUILD_ROOT e seus subvolumes, com RUNs, raízes, saída Stage4, binpkgs, distfiles, cache Portage, ferramentas EFI, Gentoo fixado, K0/K3, NVIDIA, manifesto, candidatas originais e corrigidas, `prata-installer-repack.tmRwhKrE`, resultados de QA e variáveis OVMF que existam no disco.
- **Insumos autenticados.** Se já existir um `prata-inputs-fc47a513f623.RIUBwCTb` válido, confira sua assinatura externa com [verify-personal-archive.sh](../../build/verify-personal-archive.sh) e inclua-o. [archive-personal-inputs.sh](../../build/archive-personal-inputs.sh) pode gerar esse conjunto em área Linux privada quando faltarem índices de restauração, com seeds, distfiles, Stage3, snapshot, stub e rEFInd autenticados. A rotina exige staging root:0700. O arquivo cifrado dessa área pode ir para o NTFS. Só gere uma segunda cópia física se houver espaço e motivo. O conjunto seletivo não contém a árvore inteira do RUN nem suas ISOs.
- **Jogos.** Para preservar o volume inteiro, se couber, use, após uma inspeção bem-sucedida do volume, `ntfsclone --save-image --output - DISPOSITIVO_JOGOS` no volume desmontado, cifre e comprima o fluxo, gere SHA-256, e valide a releitura com `ntfsclone --restore-image --no-action -`. Para cobertura parcial, o operador precisa aprovar quais arquivos pessoais entram. Registre explicitamente os arquivos ou grupos excluídos.
- **Chaves.** Copie os backups cifrados e certificados, e preserve também o mecanismo de recuperação da chave GPG de release. Guarde passfrases ou códigos de recuperação em meio independente do Toshiba. Materiais temporários de `/run`, RAM e swap ficam fora do escopo. Se o único exemplar de uma chave existir no agente, TPM ou hardware, confirme a recuperação por um mecanismo já autorizado antes de continuar.

## Gravação e verificação dos grupos Linux

Depois de medir e autorizar o espaço, crie um diretório novo na montagem Toshiba. Para cada origem estável já montada, execute o [arquivador](../../build/preformat-tree-backup.sh). Defina `recebimento` como o diretório novo e `receita` como o caminho do checkout em seu acesso somente leitura:

```bash
bash "$receita/build/preformat-tree-backup.sh" "$origem_root" "$recebimento" system-root
bash "$receita/build/preformat-tree-backup.sh" "$origem_home" "$recebimento" home
bash "$receita/build/preformat-tree-backup.sh" "$origem_build" "$recebimento" build-root
```

Repita para cache, log, ESP, inventário privado e outros subvolumes. Cada grupo é um TAR PAX esparso com IDs numéricos, permissões, ACLs, xattrs e links, comprimido com Zstandard e cifrado em AES-256 por GnuPG. Os metadados ficam dentro do arquivo regular NTFS. O formato esparso 0.0 do GNU tar permite regenerar o fluxo para comparação. A leitura de retorno decifra e descomprime o arquivo completo, compara cada byte com uma nova serialização da origem congelada e exige sucesso de todos os processos. O backup é publicado no nome final só após essa comparação e a releitura SHA-256. Digite qualquer senha exclusivamente no pinentry. [Manual GNU tar](https://www.gnu.org/software/tar/manual/html_node/Extended-File-Attributes.html) · [Manual GnuPG](https://gnupg.org/documentation/manuals/gnupg/Operational-GPG-Commands.html)

No diretório final, calcule um manifesto agregado para os arquivos finais e guarde a soma do próprio manifesto separadamente. Inclua o checksum do clone NTFS, se houver. Após desmontagem segura e reconexão, rode `sha256sum --strict -c SHA256SUMS` em cada grupo e no manifesto agregado. Faça uma extração de ensaio em área Linux descartável com arquivos do projeto, uma amostra pessoal e os backups cifrados. Registre tamanhos, tempos, nomes dos grupos, hashes e exclusões.

## Restauração no PrataOS instalado

1. Monte o Toshiba para leitura. Verifique todos os manifestos e o hash independente do agregado. No grupo selecionado, teste a decifragem e a descompressão completas antes da extração, com `set -o pipefail` e `gpg --decrypt -- arquivo.tar.zst.gpg | zstd -tq`.
2. Extraia em uma raiz Linux **vazia**, como root, em grupos separados. Restaure as contas para os IDs corretos e confira modos, ACLs, atributos, links e arquivos esparsos antes de mover dados ao destino final.

   ```bash
   set -o pipefail
   gpg --decrypt -- archive.tar.zst.gpg | zstd -q -dc |
       tar --extract --file=- --directory="$raiz_vazia" --numeric-owner \
           --same-owner --same-permissions --acls --xattrs --xattrs-include='*' \
           --delay-directory-restore
   ```

3. Restaure o repositório com `.git` e worktrees, de preferência no caminho anterior. Se o caminho mudar, use `git worktree repair`. Verifique `git fsck --full`, `git for-each-ref`, estados e commits não publicados. Preserve o checkout do RUN.
4. Restaure o BUILD_ROOT em Btrfs privado root:0700. Compare `SHA256SUMS` e assinaturas GPG das candidatas com o chaveiro público confiável, valide seeds e `prata-inputs` e confira as assinaturas das UKIs. Mantenha os binários e distfiles autenticados para evitar recompilação.
5. Valide o acesso ao backup cifrado e o pareamento chave/certificado pelo procedimento de restauração temporária em tmpfs. Faça a verificação de QA com uma imagem e um disco virtual descartável na medida aplicável.
6. Preserve a ESP antiga como material de recuperação. Use o layout do PrataOS novo e configure rEFInd separadamente. Não importe automaticamente o fstab antigo, identidades de máquina, BootOrder ou entradas NVRAM.

O TAR conserva o conteúdo lógico e os metadados dos arquivos. Não reproduz a estrutura física da GPT, reflinks, IDs internos dos subvolumes Btrfs ou TPM/NVRAM. Registre subvolumes separadamente. Para preservar a topologia Btrfs e snapshots com semântica nativa, use `btrfs send` de snapshots somente leitura para arquivos cifrados, acompanhado de um ensaio `btrfs receive` num destino Btrfs descartável. [Documentação Btrfs](https://btrfs.readthedocs.io/en/latest/btrfs-send.html)

A liberação para formatar depende de a cobertura combinada caber e de os registros de verificação e restauração existirem. Esta revisão prepara o procedimento. Nenhum arquivo do Toshiba ou do Fanxiang foi gravado.
