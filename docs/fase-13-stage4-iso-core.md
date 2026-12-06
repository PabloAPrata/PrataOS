# Tarefa 6 — Stage 4, ISO Core e mídia de recuperação

**Última atualização: 06/12/2026.** A nova revisão Core (05/12) foi construída e verificada quanto à integridade; a homologação funcional em VM permanece pendente (C03). A Core publicada original e sua Recovery continuam imutáveis.

A [v0.1 visual do Prata Installer e do Prata Setup](prata-installer-v0.1.md#validação-de-encerramento--05122026) foi concluída em 05/12/2026. A prova de conceito usa dados simulados. A integração com o executor pertence à v0.2.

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

## Revisões e escopo vigente

| Revisão | Registros do Stage 4 | Estado e localização |
| --- | ---: | --- |
| Baseline histórico | 818 | Contagem do manifesto anterior; não identifica a Core publicada original atualmente preservada. |
| Core publicada original (04/12) | 833 | `artifacts/iso/`; 10 aplicativos Core, incluindo Kate; preservada com a Recovery original. Regressão 03.5 pendente. |
| Core candidata A04/A05 (05/12) | 828 | `artifacts/iso/new.20261205/`; 9 aplicativos Core, sem Kate. Build e verificações de integridade aprovados; homologação C03 pendente. |
| Full candidata C02 (05/12) | 853 | `artifacts/iso/new.20261205-full/`; derivada da nova Core, com 25 registros adicionais. Não é a Full definitiva. |

Os números são registros do manifesto de pacotes instalados, não quantidade de aplicativos de desktop. Os artefatos de revisões diferentes têm nomes iguais: identificar sempre a edição, o diretório e o SHA-256. A mídia QA da tarefa 02.4 usa o Stage 4 original de 833 registros, não a nova Core; a confiança assinada exclusivamente para QA corresponde ao payload original.

A Core e a Full candidatas atuais não oferecem uma sessão Plasma no Live de produção: o desktop integra o payload instalado. O Live gráfico independente QA v2 foi construído e homologado em 06/12 nos três cenários Polkit, sem alterar o payload Core original. A integração gráfica da Full definitiva pertence ao Installer v0.3. Ver [contrato do Installer](prata-installer-v0.2.md) e [manifesto Full](fase-13-full-manifest.md).

## Construção na Builder

**Procedimento histórico da primeira mídia:** os comandos a seguir documentam a construção original. Não executá-los contra `media/releases/` para uma revisão nova. Revisões posteriores devem usar diretórios separados de trabalho e release, com as opções efetivamente suportadas pelo checkout (`PRATA_MEDIA_WORK`, `PRATA_MEDIA_RELEASE` e perfil quando aplicável), preflight e autorização do operador. Preservar os artefatos e manifestos publicados; não regenerar checksums para aceitar divergências.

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

A saída da construção original fica em `/var/lib/gentoo-performance/media/releases/`. Para A04, a nova revisão ficou em `/var/lib/gentoo-performance/media/releases.new.20261205/` (diretório de release separado registrado no ROADMAP).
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

**Evidência histórica, anterior a A04/A05.** Os resultados abaixo não homologam a revisão de 828 registros. A contagem de 818 registros refere-se ao manifesto antigo. O inventário A02 encontrou 833 registros na Core publicada preservada; não há evidência suficiente para atribuir todos os testes históricos ao mesmo hash dessa mídia. Repetir as verificações conforme 03.5 e C03, separadamente.

> **Requisito de configuração VMware:** o instalador identifica o disco vazio via
> `/dev/disk/by-id/`. Em VMs VMware com disco SCSI (`lsilogic`), o guest só expõe
> WWN/SERIAL (e portanto o symlink de by-id) quando o `.vmx` define
> `disk.EnableUUID = "TRUE"`. Sem essa propriedade, o `lsblk` mostra SERIAL e WWN vazios
> e `/dev/disk/by-id/` não lista o disco — o instalador aborta antes de gravar.
> Adicionar a propriedade ao `.vmx` antes do primeiro boot e rodar `udevadm settle`
> dentro da VM antes de verificar.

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

## Histórico de QA — Aplicativos Core ausentes (04/12/2026)

Na QA da Fase 13 foi confirmada a ausência de `kde-apps/konsole` e
`kde-apps/dolphin` no Stage 4 da ISO Core: executáveis ausentes, registros
`/var/db/pkg/` ausentes e arquivos `.desktop` ausentes. O manifesto gerado
(`manifests/fase-13-stage4-packages.txt`, gerado em build a partir do rootfs)
mostra apenas `kde-apps/kio-extras` e `kde-apps/libkexiv2`; nenhum dos dois
apps aparece.

Causa: o conjunto de pacotes do desktop era `kde-plasma/plasma-meta`
(`build/build-packages.sh` e `packages/fase-03-grupos.txt`), que não depende
de Konsole nem de Dolphin — eles nunca foram adicionados explicitamente.

### Conjunto Core (9 aplicativos)

Componentes fundamentais do Gentoo Core, adicionados explicitamente ao grupo
`desktop`:

| Pacote | Função |
| --- | --- |
| `kde-apps/konsole` | Terminal gráfico |
| `kde-apps/dolphin` | Gerenciador de arquivos |
| `kde-apps/ark` | Gerenciador de arquivos compactados |
| `kde-plasma/spectacle` | Captura de tela |
| `kde-apps/gwenview` | Visualizador de imagens |
| `kde-plasma/plasma-nm` | Gerenciamento gráfico de rede |
| `kde-plasma/plasma-pa` | Controle de áudio |
| `kde-plasma/kscreen` | Configuração de monitores |
| `kde-plasma/kinfocenter` | Informações do sistema |

Nota: a tabela de componentes do usuário listava `kde-apps/spectacle`; o
pacote correto no Gentoo (confirmado no manifesto e nos binpkgs) é
`kde-plasma/spectacle`.

`kde-plasma/spectacle`, `kde-plasma/plasma-nm`, `kde-plasma/kscreen` e
`kde-plasma/kinfocenter` já estavam instalados como dependências de
`plasma-meta`; agora estão declarados explicitamente para proteger o conjunto
Core contra alterações de dependências. Os demais — `konsole`, `dolphin`,
`ark`, `gwenview` e `plasma-pa` — são novos. O `kde-apps/thumbnailers`
necessário para os miniaturas do Dolphin é resolvido pelo Portage como
dependência (simulação sem conflitos; download total informado de 7.774 KiB
para os três primeiros).

### Correção aplicada no código-fonte

- `build/build-packages.sh` e `packages/fase-03-grupos.txt`: o grupo `desktop`
  agora inclui os 9 aplicativos Core listados acima.
- `tests/media/check-stage4.py`: verificação automatizada antes do
  empacotamento — executáveis (quando existem), registros de Portage e arquivos
  `.desktop` (quando existem) de todos os aplicativos do conjunto Core. O build
  aborta se algum item estiver ausente.

**Atualização (05–06/12/2026):** a reconstrução do Stage 4 e das mídias Core/Recovery da nova revisão foi executada em A04, e a integridade foi revalidada em A05. A instalação offline e os demais critérios funcionais ainda não foram repetidos nessa revisão. Os manifestos publicados `manifests/fase-13-*.txt` descrevem a Core original preservada; os manifestos da candidata ficam junto aos seus próprios artefatos. Não misturar nem editar manualmente contagens, hashes ou proveniência. Os kernels K0/K1/K2 e as otimizações existentes foram preservados.

- [Manifesto do Stage 4](../manifests/fase-13-stage4.txt)
- [Pacotes instalados](../manifests/fase-13-stage4-packages.txt)
- [SHA-256 dos artefatos](../manifests/fase-13-media-sha256.txt)

## Nova revisão Core — A04/A05 (05/12/2026)

### Decisão de produto e rebuild

A03 fixou os nove aplicativos Core da tabela acima, sem Kate. A04 removeu do rootfs de build `kate`, `kate-addons`, `kate-common`, `kate-lib` e `threadweaver` (sem dependentes na avaliação registrada), preservando as bibliotecas ainda necessárias ao Plasma e aos aplicativos instalados. A contagem passou de 833 para 828 registros. Nenhuma reconstrução de binpkgs foi registrada nessa etapa. O build manteve o snapshot Gentoo `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c` e o perfil genérico `-O2 -pipe`.

As correções BL-001 (remoção somente do atalho indisponível do Discover), Flatpak (`X`, versão fixada `1.18.4`) e uinput estão presentes nas configurações de build e devem passar por regressão funcional na nova mídia. A inspeção estática não comprova associações de arquivos, autenticação, jogos ou funcionamento do painel após login.

### Artefatos da candidata (A04, cópia A05)

Diretório no host: `artifacts/iso/new.20261205/`. Nomes, tamanhos e hashes registrados no ROADMAP:

| Artefato | Bytes | SHA-256 |
| --- | ---: | --- |
| `gentoo-prata-core-stage4.tar.zst` | 3 164 669 380 | `cf14133ffc3ae72c1ea14596c65fedf84b485ed023ece2131b36026da0f9e742` |
| `gentoo-performance-core-amd64.iso` | 4 833 705 984 | `1c3aadb403e352a7db08887b803bf5c03c5622b388ef189f94e8c69b367346af` |
| `gentoo-performance-recovery-amd64.iso` | 620 945 408 | `5cf0e95e49b56a156d5d61699507351e30f7508476189296ef222cad7e311aa2` |

Manifesto da candidata: `project=35ba4d01c9d9afba858bfc5efacfe966796f485f`, `gentoo=c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`, `compiler=16.2.1`. O hash de projeto é uma referência de procedência, não comprovação de build reproduzível: o rootfs e o working tree possuíam alterações registradas. A Core original, com Stage 4 `cb9f92b57ac195bd577540fda28be65bda9008ae3fe9bfb105161ad166054790` e ISO Core `c1c970a0f30e6a1341e9a067607795b07255cbfb71b9122b81f48ef95741781c`, não foi substituída.

### Verificações realizadas

- [x] SHA-256 dos três artefatos contra os manifestos originais da candidata A04; cópias completas recuperadas em A05.
- [x] `zstd -t` e inspeção `tar -tf` do Stage 4.
- [x] `check-stage4.py`: auditoria de higienização e nove aplicativos presentes (executáveis, registros de Portage e `.desktop` aplicáveis).
- [x] Ausência do Kate verificada no tarball; 828 registros em `installed-packages.txt`.
- [x] El Torito UEFI registrado para Core/Recovery; isso não comprova boot.

Para uma conferência futura, somente leitura, no host:

```bash
cd artifacts/iso/new.20261205
sha256sum --strict -c SHA256SUMS
sha256sum --strict -c stage4.sha256
zstd -t gentoo-prata-core-stage4.tar.zst
```

Não utilizar os manifestos da Core original para verificar a candidata. Preservar o log e os manifestos de A04/A05; qualquer divergência bloqueia a homologação até investigação.

### Homologação funcional pendente — C03

Usar VM descartável, UEFI, VMDK vazio autorizado, `disk.EnableUUID = "TRUE"`, sem discos físicos expostos. Identificar a revisão pelo hash, não pelo nome do arquivo. Registrar logs, resultado e evidências por critério:

- [ ] Boot UEFI da nova Core, proteção da mídia e inventário correto.
- [ ] Recusa de payload adulterado antes de escrita, com destino descartável e contadores antes/depois.
- [ ] Instalação offline, boot independente da ISO com K1 e login local.
- [ ] Nove aplicativos Core no sistema instalado, associações e regressão BL-001 (atalho Discover indisponível).
- [ ] DHCP, DNS e HTTPS após reboot, áudio virtual e funcionamento do desktop.

A regressão da Core publicada original continua em **03.5**; a Recovery publicada original continua em **03.6**, preservando `@home` e validando ESP conforme o contrato de recuperação. C03 é complementar, não redefine esses IDs. A mídia Recovery candidata também não deve ser promovida sem homologação correspondente. A instalação física K2/NVIDIA pertence à Fase D. Nenhuma promoção da Core candidata é automática.

Referência de estados e dependências: [ROADMAP.md](../ROADMAP.md). Fonte desta atualização: registros A03–A05, resultados de terminal fornecidos pelo operador e documentação consolidada em 06/12/2026; nenhuma nova instalação, inspeção de artefatos no host ou homologação foi executada durante a atualização documental.

### Integração Polkit nas próximas revisões

`build/build-stage4.sh` invoca `prata_polkit_build` no staging, com os dois patches fixados, compilação de fonte e manifesto de hashes incorporado a `stage4.manifest`. A proteção contra sobrescrita exige `PRATA_MEDIA_WORK` novo. A Core original e candidata permanecem intactas; nenhuma nova Core/Full foi gerada com a correção. Ver `docs/qa-polkit-02.4.md` para evidências, hashes e limites.
