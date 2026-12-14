# Migração da construção de dezembro para UEFI Secure Boot

> Registro histórico do RUN. Para preparar a Live atual, siga o [reempacotamento UEFI](recuperar-ambiente.md#live-uefi-para-homologação-da-instalação).

O RUN de origem `7e17b46db77f.4xAiVe7Q` usa o commit `7e17b46db77ffad6854d11322a8a1330508d5e79` e o snapshot Gentoo `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`. O diário registra target (950/950) e Live (850/850) concluídos. A migração produziu o candidato Secure Boot do RUN `fc47a513f623.RIUBwCTb`. Consulte a [proveniência](proveniencia.md) para as correções efetivamente feitas e o [roteiro de reconstrução](reprodutibilidade.md) para um RUN novo. A área física do RUN é privada. Os números de reaproveitamento só ficam disponíveis depois de inventariar os GPKGs e simular o resolvedor. [Diário do RUN](build-2026-12-09-10.md)

## 1. Preservar e inventariar a origem

- Mantenha o checkout original, `BUILD_ROOT`, RUN, logs, caches e marcadores no lugar. Colete evidência somente leitura, depois que as filas estiverem estáveis. Confirme o término do Recovery pela fila, log e banco Portage. Registre o estado do replay e qualquer falta de GPKG.
- Registre, para target, Live e Recovery, CPV, SLOT, USE, ABI, build ID, origem, configuração efetiva, snapshot e SHA-256 dos GPKGs. Preserve o índice do binhost oficial, as evidências de verificação Gentoo e os GPKGs locais dos ebuilds residuais. Um pacote instalado na árvore sem GPKG disponível é uma lacuna de reaproveitamento.
- Separe target Zen 3 e mídias x86-64 genéricas. O cache `live/var/cache/binpkgs-target` pertence à simulação descartada e fica fora das seleções. Mantenha a licença NVIDIA registrada separadamente.

## 2. Preparar entradas autenticadas para o RUN novo

Copie ou faça reflink dos GPKGs selecionados para três diretórios de insumos separados. Use as cópias para montar os índices e fazer todos os testes. Cada diretório segue este contrato:

| Arquivo | Conteúdo |
| --- | --- |
| `binpkgs/` | GPKGs regulares, na estrutura categoria/pacote. Para as mídias, inclua binários oficiais verificados e os GPKGs dos ebuilds residuais compatíveis. |
| `build.txt` | Linhas `snapshot=<commit>` e `tree=target`, `tree=live` ou `tree=recovery`, seguidas da configuração `make.conf` registrada na origem. Preserve todas as atribuições de flags e `VIDEO_CARDS`. A receita compara o texto dessas atribuições com a árvore nova. |
| `SHA256SUMS` e `SHA256SUMS.sig` | Manifesto com caminhos `./build.txt` e `./binpkgs/...`, gerado a partir das cópias, com assinatura destacada pela chave GPG da release. Vincule ao manifesto também o inventário e a proveniência arquivados. |

O script aceita para target tanto essa entrada quanto um candidato já assinado. Assinar um inventário atesta sua origem. Confira primeiro que os GPKGs do RUN local correspondem aos logs, ao pacote instalado, à configuração e aos insumos. Para binários oficiais, preserve a verificação original e associe cada build ID ao índice verificado. Mantenha fora do Git os dados operacionais com identificadores.

## 3. Resolver e liberar apenas a fila residual

Após autorização para a rodada de build, use checkout limpo da receita integrada, novo `BUILD_ROOT` ou espaço isolado compatível e um novo RUN. Configure `SECURE_BOOT=signed`, `SB_REUSE_CANDIDATE` para target, `SB_REUSE_LIVE` para Live e `SB_REUSE_RECOVERY` para Recovery. Forneça os certificados e os binários EFI autenticados. [Insumos Secure Boot](secure-boot.md#insumos-e-reuso)

Depois de `make preflight` e `make rootfs RUN=<novo RUN>`, execute `make plan-packages RUN=<novo RUN>`. Esse alvo autentica e importa os insumos, recria o índice local com `emaint --fix binhost` e roda o resolvedor offline. Ele exige que a quantidade indexada corresponda aos GPKGs importados e grava planos separados para toolchain, target, Live e Recovery. Veja `logs/index-<árvore>.log` para PKGDIR, FEATURES e diagnósticos de assinatura. Um plano com entrada de reuso e zero binários selecionados termina com erro. Um item via ebuild precisa de inspeção para distinguir compilação de empacotamento de binário ou dados. A primeira projeção do target usa a Stage 3 antes do bootstrap. Compare com a fila efetiva depois da toolchain, caso seja aprovada sua instalação.

Antes da fase que compila, confira a simulação versionada em chroot isolado de cada árvore nova com seu conjunto de GPKGs autenticados e `--pretend --emptytree --usepkg=y --getbinpkg=n --binpkg-respect-use=y --binpkg-changed-deps=y`. Registre CPV, build ID, pacote aceito, motivo de rejeição e itens de fonte. Compare também arquitetura, perfil, USE, ABI, flags e política NVIDIA. Caso o resolvedor rejeite grande parte de uma fila, corrija as entradas ou a política de compatibilidade antes de autorizar a execução. Reaproveite todo GPKG autenticado que o Portage aceitar sob essa política.

| Componente | Ação esperada |
| --- | --- |
| Toolchain, GNOME, Firefox, Mesa e demais pacotes da origem | Reusar os GPKGs aceitos, cada qual na árvore de origem correspondente. A mudança de dependências de um pacote pode abrir uma fila residual. |
| systemd no target e ferramentas Secure Boot | Resolver a alteração para `boot,ukify`, `sbsigntools`, `installkernel` e `cryptsetup` quando faltarem. Reusar builds compatíveis autenticados quando disponíveis. |
| K0, K1 e K2 | Preservar os arquivos publicados. Reusar K0 e seus módulos assinados. |
| K3 e NVIDIA | Recompilar o K3 com o certificado de módulos, mantendo a configuração de desempenho. Reconstruir os módulos externos contra o novo kernelrelease, se a licença da seleção já estiver autorizada. |
| Mídias e payload | Gerar initramfs, UKIs, árvores dm-verity, Stage 4 e ISOs novos. Antes do empacotamento, conferir que nenhuma cópia de cache integra os sistemas de arquivos distribuídos. |

O Replay usa um `PKGDIR` separado, com uma instância por CPV instalado no Target. A seleção confronta o GPKG com a VDB, incluindo SLOT, USE, ABI, `BUILD_ID`, `BUILD_TIME` e `BINPKGMD5` quando registrados. A receita verifica GPKGs e registra caminho, CPV e SHA-256 em `output/replay-binpkgs.tsv`. O resolvedor offline usa `--usepkgonly --binpkg-respect-use=y --binpkg-changed-deps=y`. Para os CPVs conhecidos de `unzip` e `xmlto`, o Replay usa as flags `natspec` e `text` registradas no Target, mesmo quando o perfil desktop estabelece outros valores. Se a instância exata estiver ausente ou for ambígua, consulte `logs/replay-selection.log` e recupere o GPKG com proveniência verificada antes de continuar. A comparação final exige CPVs, SLOT, USE e ABI_X86 iguais nas duas árvores, incluindo as flags `abi_x86_*` registradas em USE. Arquive o que entrou por reuso e o que foi compilado. Preserve a trilha de recuperação antiga até homologar a nova.

## 4. Homologação e retorno

A suíte local cobre firmware OVMF com um aplicativo EFI de teste, adulteração, assinatura do payload e contratos do instalador. Falta passar a matriz com artefatos reais: boot óptico e USB de ambas as ISOs, Calamares offline em disco descartável, primeiro boot por rEFInd, módulos K0/K3 e NVIDIA, atualização e rollback. Valide também CPU e ABI do payload, boot e tempo de carregamento e os benchmarks físicos já definidos.

Valide depois, em janela física autorizada, os caminhos Windows direto e via rEFInd, a preservação da ESP Windows e da PK, KEK, db e dbx, a transição Microsoft/OEM de 2023, TPM 2.0, BitLocker e recuperação por K0. Faça os backups previstos. A tag de segurança registra o estado da receita antes da integração. Se o candidato falhar, preserve os artefatos e a evidência do RUN novo e use o checkout original ou a tag para reproduzir a receita anterior. [Matriz de homologação](secure-boot.md#evidência-e-gates)
