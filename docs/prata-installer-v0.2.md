# Prata Installer v0.2

## Primeira entrega · inventário somente leitura

O [Prata Engine](../installer/engine/) expõe `GetInventory` na interface D-Bus `org.prataos.Installer1`. O [XML da interface](../installer/interfaces/dbus/org.prataos.Installer1.xml) define a primeira assinatura pública. A CLI `--inspect` imprime a mesma consulta em JSON. Nesta entrega, o Engine é iniciado manualmente para validação e o Installer continua com os dados simulados da v0.1.

A resposta devolve UEFI, confirmação da origem da mídia live, arquitetura, modelo do processador, memória e inventário de armazenamento. Cada disco ou unidade óptica devolve, nessa ordem, identificador persistente, caminho informativo do kernel, modelo, transporte, capacidade em bytes, indicação de elegibilidade e lista de motivos. Um identificador vazio representa a ausência de link `/dev/disk/by-id/`. O caminho do kernel serve para diagnóstico.

O inventário reutiliza os critérios da CLI para disco inteiro, identificador persistente, capacidade, montagens, dependências e assinaturas de armazenamento. O limite de 8 GiB corresponde à Core. A capacidade da Full será verificada quando o plano puder referenciar um payload. A detecção da mídia live parte do ponto de montagem do Dracut e segue discos, partições, dispositivos empilhados e o arquivo de origem de imagens loop. Sem conseguir atribuir a mídia a um dispositivo, todos os destinos ficam inelegíveis. O mesmo vale fora de UEFI. Os motivos são códigos estáveis para tradução na interface futura.

## Executar os testes

Na raiz do projeto, em Linux:

```bash
export CARGO_TARGET_DIR="$HOME/prata-engine-v02-target"
cargo test --locked --manifest-path installer/engine/Cargo.toml
cargo build --locked --manifest-path installer/engine/Cargo.toml
"$CARGO_TARGET_DIR/debug/prata-engine" --inspect
bash tests/engine/check-inventory-dbus.sh "$CARGO_TARGET_DIR/debug/prata-engine"
```

O teste D-Bus inicia um barramento de sessão descartável. O inventário usa util-linux para as sondagens de armazenamento e um limite de tempo por comando. Uma sondagem de assinatura sem permissão ou que falhe torna o destino inelegível.

### Verificação desta entrega

Cinco testes Rust e a verificação do contrato D-Bus passaram no WSL. O binário compilado no WSL também foi executado na Testing VM com Gentoo, kernel K1 e o snapshot `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`. O Engine identificou dois VMDKs pelos seus WWNs. Como a VM iniciou pelo sistema instalado, o inventário relatou a ausência de uma mídia live verificável e rejeitou ambos. A proteção de mídias em loop e dispositivos empilhados foi exercitada com fixtures. O boot por mídia live real fica para a próxima rodada do Engine.

## Segundo incremento · plano e autorização de simulação

`Prepare(device_id, expected_size_bytes)` reconsulta um destino elegível e retorna uma revisão para o layout atual da Core, com GPT, ESP de 2 GiB, Btrfs e os subvolumes existentes. O plano expira após 120 segundos. Há um plano por remetente D-Bus. Preparar outro plano invalida o anterior. Além do identificador persistente e do tamanho, o Engine registra a sequência do disco no kernel (`diskseq`).

A revisão devolve, em ordem, ID do plano, ID persistente do disco, modelo, tamanho em bytes, validade em segundos, tamanho da ESP em bytes, rótulos de layout e frase de confirmação.

`StartTest(plan_id, confirmation, allow_interaction)` exige a confirmação exibida na revisão e só pode usar o plano do remetente. O Engine passa a identidade do remetente diretamente ao Polkit, para a ação específica de simulação. Uma tentativa que chega ao Polkit consome o plano. O resultado `simulated` indica que autorização, pré-verificação somente leitura e revalidação final passaram.

O processo iniciado com `--session` rejeita `StartTest`. A [configuração do barramento](../installer/interfaces/dbus/org.prataos.Installer1.conf) e a [ação Polkit](../installer/interfaces/polkit/org.prataos.installer.policy) foram preparadas para validação no barramento de sistema. Nenhuma delas é instalada pelo teste. A ação exige autenticação administrativa de uma sessão local ativa e não retém a autorização.

Além dos testes anteriores, rode a suíte que usa um Polkit simulado em um barramento descartável:

```bash
dbus-run-session -- env PRATA_TEST_PRIVATE_BUS=1 \
  cargo test --locked --manifest-path installer/engine/Cargo.toml \
  dbus_tests::plan_and_simulation_use_polkit_and_recheck_the_disk -- --ignored --exact
```

Essa suíte usa um disco de fixture para exercitar a revisão, o isolamento entre remetentes, a recusa de autorização, a troca do disco durante a autorização e o sucesso simulado de uso único. Os nove testes Rust unitários, o teste com autoridade simulada e a conferência do XML D-Bus passaram no WSL. A integração com um agente Polkit real na sessão live ainda precisa de validação.

## Terceiro incremento · pré-verificação da Core e Polkit no Gentoo

A CLI Core compartilha a verificação dos arquivos com o modo `--preflight`. O leitor de manifestos aceita os quatro nomes conhecidos da mídia e recusa entradas duplicadas, caminhos externos e arquivos simbólicos. A pré-verificação completa termina após verificar a mídia e a elegibilidade do disco.

```bash
prata-install --preflight /dev/disk/by-id/IDENTIFICADOR virtual [SHA256_DO_MANIFESTO]
```

Em sucesso, o stdout traz dois registros TSV, `PRATA_PREFLIGHT_V1` com perfil e SHA-256 do manifesto canônico, seguido de `PRATA_DISK_V1` com tamanho e `diskseq`. Os diagnósticos vão para stderr. O hash opcional é calculado sobre as linhas normalizadas no formato emitido por `sha256sum`, com dois espaços antes do nome e terminação LF. A autenticação dessa referência ainda depende de uma fonte confiável fora da mídia e da interface.

O fluxo interativo conserva os prompts de senha e a frase `FORMATAR`. O processo pai segura o mesmo `flock` usado pelo particionamento direto durante o deploy e a limpeza. O script de layout confere tamanho e `diskseq` sob esse bloqueio e revalida após a confirmação. O teste com gravadores substitutos cobre mídia corrompida, manifesto substituído com os hashes recalculados, destino somente leitura, disco trocado após a confirmação, bloqueio durante deploy e limpeza, e falha de montagem. Para reproduzir, execute `bash tests/engine/check-core-preflight.sh` como root em uma VM de testes com namespaces de montagem.

A ISO Core publicada conferiu com o SHA-256 local. Em montagem somente leitura separada do host, a pré-verificação validou seus quatro artefatos e recusou um identificador inexistente sem emitir registros de sucesso. A suíte Bash passou com o controle de hash e de bloqueio no WSL, e a regressão do Engine também passou. A mídia publicada não foi reconstruída nesta etapa.

Na Testing VM, o Polkit real carregou a ação e registrou o agente KDE em uma sessão Wayland ativa. `CheckAuthorization` com o nome único no barramento de sistema retornou `authorized=false, challenge=true`, sem solicitar autenticação interativa. Uma sonda diagnóstica anterior usando o tipo alternativo `unix-session` fez o Polkit 126 abortar. O systemd recuperou o serviço e a consulta com `system-bus-name`, usada pelo Engine, completou com o mesmo PID da autoridade. As configurações temporárias de QA foram removidas.

## Quarto incremento · pré-verificação autenticada no Engine

Depois do Polkit, o Engine confere o destino, verifica a assinatura da referência da Core e transmite o hash ao executor em modo `--preflight`. Ele compara perfil, SHA-256, tamanho e `diskseq` dos registros retornados pelo Bash e revalida o destino mais uma vez antes de retornar `simulated`. A integração usa o perfil virtual da Core e os caminhos abaixo. O cliente D-Bus informa apenas o plano, a confirmação e a opção de solicitar autenticação.

| Arquivo do sistema | Conteúdo |
| --- | --- |
| `/usr/share/prata-installer/trust/core-manifest.ref` | Linha `PRATA_CORE_MANIFEST_V1<TAB><sha256><LF>` com o SHA-256 do manifesto canônico. |
| `/usr/share/prata-installer/trust/core-manifest.ref.sig` | Assinatura OpenPGP destacada da linha exata. |
| `/usr/share/prata-installer/trust/releases.gpg` | Chaveiro público do release autorizado. |
| `/usr/lib/prata-installer/install-core.sh` | Executor já utilizado pela Core. O Engine chama exclusivamente a opção `--preflight`. |

Os caminhos precisam apontar para arquivos regulares controlados por root, com diretórios igualmente protegidos. O `gpgv` verifica os mesmos bytes que o Engine interpreta e usa apenas o chaveiro indicado. A configuração de distribuição, a chave pública oficial e a referência assinada precisam vir de um sistema confiável, independentemente do payload verificado. O chaveiro de distribuição precisa ser atualizado ao revogar ou substituir chaves. [Manual do gpgv](https://www.gnupg.org/documentation/manuals/gnupg/gpgv.html)

Os testes usam chaves OpenPGP efêmeras. A referência intacta passa, e alteração do texto ou assinatura por uma chave de fora do chaveiro falham. O teste do executor confere a chamada somente leitura e rejeita evidências para outro hash ou outra sequência de disco. O teste D-Bus cobre também a recusa de pré-verificação e a troca de destino durante a pré-verificação.

No WSL, passaram 11 testes unitários, a integração com Polkit simulado, o teste de contrato D-Bus e a regressão Bash com gravadores substitutos. Os logs estão em `artifacts/prata-engine-v0.2/`.

## Quinto incremento · empacotamento da referência assinada

O [empacotador da Core](../build/core-release-trust.sh) usa o mesmo leitor de manifesto que a pré-verificação. O modo `reference` exige os quatro artefatos da Core, confere seus hashes e testa a leitura do Stage 4. O modo `package` compara a referência assinada com o manifesto da mídia de destino, exige exatamente uma chave primária pública com o fingerprint aprovado, verifica a assinatura com `gpgv` e publica os três arquivos juntos em um diretório novo. Na sessão live, a pré-verificação do Engine confere novamente a assinatura e o conteúdo dos artefatos.

Use um payload produzido pela Builder ou previamente verificado por uma fonte confiável. Execute a assinatura no ambiente do responsável pelo release e defina `FINGERPRINT` a partir do registro oficial de chaves do projeto. Transfira para o empacotamento apenas a referência, a assinatura destacada e o chaveiro público. Mantenha a chave privada no ambiente de assinatura. [Manual do GnuPG](https://www.gnupg.org/documentation/manuals/gnupg/Operational-GPG-Commands.html)

```bash
# Na raiz do projeto, defina PAYLOAD_DIR e FINGERPRINT antes de executar.
bash build/core-release-trust.sh reference "$PAYLOAD_DIR" > core-manifest.ref
gpg --local-user "$FINGERPRINT" --detach-sign \
    --output core-manifest.ref.sig core-manifest.ref
gpg --export "$FINGERPRINT" > releases.gpg
bash build/core-release-trust.sh package "$PAYLOAD_DIR" \
    core-manifest.ref core-manifest.ref.sig releases.gpg "$FINGERPRINT" ./core-trust
```

O diretório pai deve existir. O empacotador recusa sobrescrever uma saída existente e rejeita pacotes com chaveiro múltiplo, material privado, fingerprint diferente, referência divergente ou assinatura inválida. Reproduza a verificação com `bash tests/engine/check-core-release-trust.sh`. No WSL, esse teste, os 11 testes Rust, a integração D-Bus com Polkit simulado, a conferência do contrato D-Bus e a regressão Bash com gravadores substitutos passaram.

O SHA-256 da ISO Core publicada conferiu com o registro local. Em montagem somente leitura, o empacotador verificou os quatro artefatos e gerou a referência com SHA-256 `fe84288e11757d799119ebd7b0d40405f6ac9377b4f5f34df5f55e4b418cce86`. A assinatura do pacote `artifacts/prata-engine-v0.2/core-trust-QA.tar.gz` foi validada novamente após descompactar o pacote, e a referência conferiu com o manifesto original da ISO. A chave de QA era efêmera. A inspeção do SquashFS via `unsquashfs` encontrou `/usr/bin/gpgv` na imagem, em uma verificação estática. O log está em `artifacts/prata-engine-v0.2/pacote-trust-iso-core.txt`. As ISOs publicadas foram preservadas.

## Sexto incremento · pré-voo autenticado na Testing VM

O [teste de runtime](../tests/engine/check-core-gentoo-runtime.sh) combina a ISO Core publicada, a referência assinada de QA, o verificador Rust, o `gpgv` do Gentoo e a pré-verificação Bash. Ele monta a ISO em somente leitura e expõe os arquivos de execução do Engine em um namespace temporário. O destino é um disco de 9 GiB emulado pelo kernel (`scsi_debug`) com armazenamento em memória. O teste exige evidências correspondentes ao destino e recusa uma sequência de disco divergente. O executor de QA compara os contadores de gravação do dispositivo antes e depois.

Para reproduzir, compile o executável de testes com `cargo test --locked --no-run --manifest-path installer/engine/Cargo.toml` e copie o executável indicado, a ISO, o pacote público de QA descompactado, o executor e os três scripts de `installer/` para a Testing VM. Confira o SHA-256 da ISO com o registro do release e rode como root, em UEFI, com o relógio sincronizado e o módulo `scsi_debug` disponível.

```bash
bash check-core-gentoo-runtime.sh "$ISO" "$TRUST_DIR" "$INSTALLER_DIR" "$TEST_BIN"
```

Na Testing VM, com kernel `6.18.65-gentoo-prata-k1` e GnuPG `2.5.24`, o teste passou em 43,19 segundos e os contadores confirmaram zero gravações. Na primeira execução, o relógio da VM retomada estava atrasado cerca de 5 h 34 min. O GnuPG recusou a chave de QA por ter data de criação no futuro. O teste passou após sincronizar o relógio da VM com o host. Os arquivos temporários e o dispositivo emulado foram removidos. Também passaram os 11 testes unitários Rust, a integração com Polkit simulado e a conferência do contrato D-Bus no WSL. O log do Gentoo está em `artifacts/prata-engine-v0.2/preflight-assinado-gentoo.txt`.

Esse teste isola o caminho após a autorização. A sessão KDE Wayland pertence ao sistema instalado da Testing VM. O boot por mídia live com Polkit e o teste de instalação em VMDK descartável permanecem etapas próprias.

## Sétimo incremento · barramento de sistema e Polkit real

O [cliente de QA](../tests/engine/check-core-system-dbus.py) exerce `GetInventory`, `Prepare` e `StartTest` com o Engine em `--system`. Ele verifica que o dispositivo que apresenta a ISO está protegido, usa o identificador persistente devolvido pelo inventário e confirma que outra conexão D-Bus não consegue usar o plano. Ele também verifica que uma tentativa concluída consome o plano.

Na Testing VM, a ISO Core publicada foi apresentada em somente leitura por um dispositivo SCSI local, através do loopback do Linux. O Engine enxergou a ISO por `/run/initramfs/live` em um namespace próprio. A configuração do barramento e a ação `auth_admin` do Polkit foram instaladas temporariamente. O destino continuou sendo um disco `scsi_debug` em memória. [Implementação de referência do SCSI loopback](https://raw.githubusercontent.com/open-iscsi/rtslib-fb/master/rtslib/fabric.py)

Para repetir a consulta, use o Python com `dbus-python` da Testing VM e informe os caminhos do dispositivo `scsi_debug` e do dispositivo que contém a ISO. A opção `denied` é para um usuário fora da sessão ativa. A opção `simulated` é para uma chamada administrativa com a assinatura de QA intacta.

```bash
python3 tests/engine/check-core-system-dbus.py "$QA_DEVICE" "$ISO_DEVICE" simulated
```

Passaram três cenários no barramento de sistema. O Polkit recusou a conta de QA executada fora da sessão ativa, a chamada administrativa retornou `simulated` com a assinatura intacta, e o mesmo caminho retornou erro ao adulterar a cópia temporária da assinatura. Os contadores do destino registraram zero gravações. A configuração temporária do barramento, a ação Polkit, os módulos de teste e a cópia da ISO foram removidos. O log e o executor usado no laboratório estão em `artifacts/prata-engine-v0.2/system-dbus-polkit-gentoo.txt` e `artifacts/prata-engine-v0.2/run-system-bus-qa.sh`.

A sessão KDE Wayland estava ativa no sistema instalado da Testing VM. A autorização administrativa foi exercitada por uma chamada root sem interação. A autenticação pelo diálogo gráfico durante o boot live permanece pendente.

## Oitavo incremento · instalação em VMDK descartável

A rodada usou uma VM VMware nova, com UEFI, quatro vCPUs, 8 GiB de RAM, rede desligada e um único VMDK de 32 GiB. A ISO Core publicada foi conectada como unidade óptica e seu SHA-256 conferiu com o registro local. Os scripts atuais do checkout foram copiados para `/run` pelo console serial para testar a versão atual do instalador Bash sobre o payload original da Core. As imagens Core e Recovery foram preservadas.

Depois de sincronizar o relógio da VM, o `gpgv` do Live confirmou a assinatura de QA, e `--preflight` confirmou o manifesto, o tamanho e a sequência do disco. A tentativa com a frase de confirmação incorreta retornou código 2. A inspeção do VMDK continuou sem partições ou assinaturas e os contadores de escrita ficaram inalterados. O registro está em `artifacts/prata-engine-v0.2/vmdk-preflight.txt`.

Após a confirmação válida, o executor Bash criou a GPT, a ESP de 2 GiB e o Btrfs, extraiu o Stage 4 e instalou o systemd-boot. O primeiro VMDK iniciou sem a ISO pelo K1, mas o teste automatizado esperava `Password:` e parou diante do prompt localizado `Senha:`. Após corrigir o teste, uma instalação completa em um segundo VMDK vazio passou com o mesmo payload e os mesmos scripts.

No segundo VMDK, o kernel `6.18.65-gentoo-prata-k1` iniciou em UEFI pelo `prata-k1.conf`. O login serial da conta criada e o login administrativo passaram com as senhas geradas para a rodada. O diretório pessoal estava gravável para a conta, `local-fs.target` ficou ativo, os oito subvolumes esperados estavam presentes e o systemd-boot listou as entradas K0 de recuperação. O `findmnt --verify` retornou zero erros e um aviso de recarga do `fstab`. As montagens de `/`, `/boot` e `/home` conferiram com o plano. A prova do segundo boot está em `artifacts/prata-engine-v0.2/vmdk-install-boot-confirmed.txt`. A regressão Bash com gravadores substitutos também passou.

A instalação real desta rodada usou a CLI Bash com a Core publicada. A simulação autorizada do Prata Engine continua sendo o ponto de entrada D-Bus. O primeiro login no Plasma ainda precisa de validação nesse cenário.

## Nono incremento · interrupção e recuperação em VMDKs descartáveis

O [teste de interrupção](../tests/engine/check-core-interruption.sh) usa um VMDK novo de 32 GiB e a ISO Core publicada em UEFI. Ele delega a leitura do payload ao `zstd` do Live e pausa somente no ponto em que o executor já criou as partições e começaria a extração do Stage 4. Em seguida, envia `SIGTERM` ao grupo do instalador, confere a desmontagem e a liberação do lock, e tenta novamente o pré-voo sobre o disco com partições. O teste exige que o pré-voo recuse o disco sem novas gravações.

O ensaio de interrupção passou no VMware. O Bash terminou com código 143, limpou as montagens e liberou o lock. O pré-voo subsequente detectou as partições e recusou o VMDK sem alterar os contadores de gravação. Na preparação do teste, foi necessário resolver o caminho do `zstd` original antes de inserir a ferramenta de pausa no `PATH`. O registro está em `artifacts/prata-engine-v0.2/vmdk-interruption.txt`.

O ensaio de restauração usa um clone separado do VMDK instalado e a ISO Recovery publicada. O cenário salva um ponto com a raiz e a ESP, altera um arquivo em `@root`, outro em `@home` e a configuração de boot na ESP. A verificação após a restauração exige o retorno de `@root` e da ESP ao ponto salvo, a preservação da alteração em `@home` e um novo boot pela entrada K1.

A ISO Recovery conferiu com o SHA-256 publicado e iniciou em UEFI após restringir temporariamente a classe de boot da VM à unidade óptica. Foi criada uma credencial administrativa temporária apenas no clone para preparar o ensaio. A confirmação incorreta de `restore` foi recusada sem gravações. A confirmação correta restaurou `@root` e a ESP, preservou `@home` e manteve a raiz substituída em `@root-abandoned-*`. O K1 iniciou novamente sem ISO e `local-fs.target` ficou ativo. O `btrfs check --readonly` executado depois do reboot concluiu sem erros de estrutura. Os registros estão em `artifacts/prata-engine-v0.2/vmdk-recovery.txt` e `artifacts/prata-engine-v0.2/vmdk-recovery-filesystems.txt`.

O kernel emitiu um aviso de desmontagem da ESP durante a restauração. A inspeção offline com `fsck.fat -n` confirmou o marcador de desmontagem incorreta. Como `fsck.fat` está ausente da ISO Recovery publicada, o executável foi carregado na RAM apenas para QA. O reparo foi aplicado somente à ESP desmontada do clone, e uma nova checagem somente leitura retornou código zero. A origem do marcador segue sem confirmação. Os registros estão em `artifacts/prata-engine-v0.2/vmdk-recovery-fat.txt` e `artifacts/prata-engine-v0.2/vmdk-recovery-fat-recheck.txt`.

## Décimo incremento · primeira sessão Plasma após a instalação

Em um clone limpo do VMDK instalado pela Core, sem rede e com a ISO desconectada, o SDDM iniciou o greeter em `seat0`. Em seguida, um drop-in temporário de QA selecionou `qauser` e `plasma.desktop` para o login automático. O SDDM iniciou a sessão Wayland pelo caminho normal do Plasma. O mecanismo usado corresponde à seção `Autologin` do SDDM. [Manual de configuração do SDDM](https://github.com/sddm/sddm/blob/develop/data/man/sddm.conf.rst.in)

O [verificador da sessão](../tests/engine/check-plasma-session.sh) confirmou `Desktop=KDE`, `Type=wayland`, `Seat=seat0`, `Active=yes` e `Service=sddm-autologin` para a conta criada pelo instalador. Os processos `kwin_wayland` e `plasmashell` pertenciam à conta, e o diretório pessoal estava no subvolume `@home` com o UID correto. Uma versão inicial do verificador usava uma lista de propriedades em um único argumento do `loginctl`. A conferência passou no clone limpo após passar cada propriedade explicitamente. O registro está em `artifacts/prata-engine-v0.2/sddm-first-login-verified.txt`.

A repetição da prova confirmou Plasma e KWin 6.7.6. O `kscreen-doctor`, executado com a conta e o socket Wayland da sessão, identificou a saída `Virtual-1` ativa em 1280 × 800 a 60 Hz. O registro está em `artifacts/prata-engine-v0.2/sddm-session-regression.txt`.

A entrada gráfica foi exercitada pelo autologin. A digitação da senha no greeter e o desbloqueio do KWallet por essa senha seguem pendentes. O drop-in foi removido e a credencial serial de administração foi revertida no clone. A configuração das imagens publicadas e as referências visuais v0.1 foram preservadas.

## Décimo primeiro incremento · inventário D-Bus no Installer

O modo `prata-installer --inventory` consulta `GetInventory` no barramento de sistema. O cliente C++ usa Qt D-Bus de forma assíncrona e valida a assinatura da resposta antes de expor os dados ao QML. A tela de compatibilidade mostra o estado UEFI, a verificação da origem da mídia live, o processador e a memória. A seleção reaproveita os cartões e exibe o identificador persistente e o estado de elegibilidade informados pelo Engine. O botão de atualização descarta a seleção anterior, assim como a perda do serviço. [Qt D-Bus](https://doc.qt.io/qt-6/qdbuspendingcallwatcher.html)

Este modo termina na tela de destino. Quando a consulta falha, a interface exibe a indisponibilidade do serviço e permite tentar novamente. A execução padrão mantém os dados simulados da v0.1, e `--setup` continua abrindo a prévia do primeiro boot. O inventário consome o contrato já publicado do Engine.

Para testar a comunicação com um executável local do Engine, use o alvo CTest que inicia um barramento descartável:

```bash
PRATA_TEST_ENGINE=/caminho/para/prata-engine \
  ctest --test-dir "$BUILD_DIR" -R prata-installer-inventory -V
```

No WSL, passaram a consulta contra o Engine Rust, a ausência e a desconexão do serviço, e o teste QML que bloqueia o avanço a partir do inventário. A suíte visual registrou 20 aprovações. As 56 capturas geradas conferiram byte a byte com os goldens da v0.1. O executável também abriu no modo de inventário com e sem o serviço, em um barramento isolado. Os registros estão em `artifacts/prata-engine-v0.2/qt-inventory-regression.txt` e `artifacts/prata-engine-v0.2/qt-inventory-app.txt`.

## Décimo segundo incremento · revisão do plano por D-Bus

No modo `prata-installer --inventory`, uma seleção elegível permite avançar do destino à revisão. O cliente C++ envia `Prepare` com o identificador persistente e a capacidade exata em bytes do inventário. A revisão usa o disco, a capacidade, a partição EFI, o layout e a frase de confirmação devolvidos pelo Engine. Os dados da instalação simulada da v0.1 continuam no fluxo padrão.

O cliente rejeita uma resposta para outro disco ou outra capacidade. Ele descarta o plano ao voltar, mudar a seleção, atualizar o inventário ou perder o serviço. O prazo exibido desconta o tempo da chamada a partir de um relógio monotônico. Quando o plano expira, a frase desaparece e a interface permite uma nova consulta. A troca física do dispositivo após a revisão continua sujeita à revalidação pelo Engine no momento da autorização. Esta entrega exibe a frase e encerra o fluxo na revisão. [Relógio monotônico do Qt](https://doc.qt.io/qt-6/qelapsedtimer.html)

No WSL, o teste Qt de `Prepare` usou um serviço de teste em um barramento descartável. Cobriu plano válido, capacidade inteira acima do limite de precisão numérica do JavaScript, destino recusado, resposta para outro disco, expiração, descarte e perda do serviço. O teste QML conferiu os dados da revisão e o retorno ao destino. Também passaram os 11 testes unitários do Engine e a integração Rust com Polkit simulado. As 56 capturas oficiais permaneceram idênticas byte a byte. Os registros estão em `artifacts/prata-engine-v0.2/qt-prepare-regression.txt` e `artifacts/prata-engine-v0.2/qt-prepare-contract-and-goldens.txt`.

## Décimo terceiro incremento · confirmação e simulação autorizada

Em `prata-installer --inventory`, o botão **Autorizar simulação** exige a frase exata de um plano válido. O cliente envia `StartTest` pela mesma conexão D-Bus de `Prepare`, com autorização interativa solicitada após o clique. Uma tentativa descarta o plano local e impede envios duplicados enquanto o Engine responde. A interface distingue conclusão, recusa, cancelamento, falha e ausência de resultado. Neste último caso, é preciso atualizar o inventário para tentar novamente. O Engine devolve `cancelled` quando o Polkit informa que seu diálogo foi dispensado e encerra a tentativa antes do pré-voo. A resposta `simulated` exige o pré-voo assinado e a revalidação do destino. O fluxo permanece somente leitura. [Resultados de autorização do Polkit](https://polkit.pages.freedesktop.org/polkit/eggdbus-interface-org.freedesktop.PolicyKit1.Authority.html)

No WSL, passaram o teste Qt do protocolo em barramento isolado e a regressão Rust com um Polkit simulado. A suíte cobriu frase incorreta, tentativa duplicada, sucesso, recusa, cancelamento, falha de pré-voo e perda do serviço. O Qt Quick Test também verificou a digitação da frase e o bloqueio durante a tentativa em 640 × 360. A abertura do diálogo Polkit na sessão live gráfica continua pendente. Os registros estão em `artifacts/prata-engine-v0.2/qt-starttest-regression.txt` e `artifacts/prata-engine-v0.2/rust-starttest-regression.txt`.

## Décimo quarto incremento · agente Polkit real em Plasma Wayland

Na Testing VM Gentoo, o cliente de QA foi iniciado pela própria sessão Plasma. Ele verificou no `logind` que o processo pertencia à sessão Wayland local e ativa de `seat0`. O Engine usou a ISO Core publicada em somente leitura para identificar a mídia e um destino `scsi_debug` em memória. A chamada sem interação exigiu autenticação e consumiu o plano. Uma segunda chamada, interativa e com plano novo, levou o Polkit a enviar `BeginAuthentication` ao processo `polkit-kde-authentication-agent-1`, identificado no barramento de sistema. [Interface dos agentes Polkit](https://polkit.pages.freedesktop.org/polkit/polkit-agents.html)

Ao encerrar o Engine de QA, o Polkit enviou `CancelAuthentication` ao mesmo agente. Os contadores de escrita do destino ficaram inalterados. O ensaio verificou a entrega e a retirada do pedido no sistema instalado da Testing. A autenticação com senha e o cancelamento pelo botão do diálogo ainda precisam ser exercitados em uma sessão live gráfica. A sessão temporária foi encerrada e a VM voltou ao greeter antes de ser suspensa. O registro está em `artifacts/prata-engine-v0.2/graphical-polkit-gentoo.txt`.

O [cliente de QA](../tests/engine/check-core-system-dbus.py) aceita `--interactive` com o resultado esperado `simulated` ou `cancelled` para repetir o ensaio interativo em uma sessão Wayland ativa. O cliente verifica a elegibilidade do destino de teste, a exclusão da mídia e o consumo do plano.

## Décimo quinto incremento · entrada interna do executor Core

O modo root `--execute-plan-v1` da CLI Core recebe, em ordem, o caminho persistente do disco, a capacidade em bytes, o `diskseq`, o SHA-256 esperado do manifesto, o hostname e o usuário. O perfil é o virtual. O chamador privilegiado verifica a referência assinada, passa o hash e envia por pipe três campos terminados em NUL, na ordem da frase `FORMATAR <id> <bytes>`, senha da conta de QA e senha de root. O chamador fecha a entrada após o último campo. As credenciais temporárias atendem ao fluxo interno de QA até a criação de conta no primeiro boot.

O executor exige a mídia somente leitura em `/run/initramfs/live`, valida os campos antes de adquirir o lock e verifica o conteúdo da mídia sob o lock. Reaproveita o particionamento da CLI, que confere capacidade e `diskseq` antes e depois de receber a confirmação. O lock permanece ativo durante a implantação e a limpeza. O Engine continua chamando apenas `--preflight`, e a interface D-Bus expõe a simulação `StartTest`.

O teste em namespace privado com ferramentas de gravação substitutas cobriu mídia gravável, input truncado ou excedente, credenciais inválidas, frase incorreta, hash divergente, capacidade ou sequência alteradas, concorrência e retenção do lock durante a limpeza. A CLI interativa e os testes Rust passaram na mesma rodada. O registro do executor está em `artifacts/prata-engine-v0.2/core-executor-plan.txt`.

Em um VMDK novo de 32 GiB, a ISO Core publicada iniciou em UEFI e o `gpgv` do Live verificou a assinatura de QA. O ensaio chamou a entrada interna diretamente. A frase incorreta foi recusada e os contadores de escrita ficaram inalterados. Com o plano válido, o executor criou a GPT, a ESP e o Btrfs, implantou o Stage 4 offline e desmontou o destino. Sem a ISO, o systemd-boot selecionou a entrada K1 e iniciou o kernel `6.18.65-gentoo-prata-k1`. Os logins seriais da conta criada e de root passaram, o diretório pessoal aceitou escrita e `local-fs.target` ficou ativo. O registro está em `artifacts/prata-engine-v0.2/vmdk-core-executor-plan.txt`.

## Décimo sexto incremento · eventos do executor Core

O modo `--execute-plan-v1` emite uma linha por evento em stdout, com quatro campos separados por tabulação e terminados por LF. Os diagnósticos das ferramentas e do executor seguem por stderr. O formato do `--preflight` e a saída interativa foram preservados.

```text
PRATA_EXECUTOR_V1<TAB>tipo<TAB>fase<TAB>código<LF>
```

`phase` anuncia o início de uma fase e usa `-` no campo de código. A sequência é `validate`, `verify_media`, `storage`, `deploy`, `configure`, `boot` e `finalize`. `storage` inclui a revalidação e as operações que podem gravar no disco. `done` usa a fase `finalize` e o código `-`. Só é emitido depois das verificações, da sincronização e da limpeza. O consumidor deve exigir `done` e saída zero para confirmar sucesso. `error` traz a fase em curso e um código estável. EOF sem evento terminal, por exemplo após `SIGKILL`, exige tratar o resultado como indeterminado.

| Fase ou condição | Códigos de erro |
| --- | --- |
| `validate` | `unsupported_environment`, `invalid_plan`, `media_unavailable`, `lock_failed`, `storage_busy` |
| `verify_media` | `payload_invalid` |
| `storage` | `storage_failed` |
| `deploy` | `deploy_failed` |
| `configure` | `configuration_failed` |
| `boot` | `boot_failed` |
| `finalize` | `verification_failed` |
| Qualquer fase aplicável | `interrupted`, `cleanup_failed` |

A regressão no WSL em namespace privado comparou a sequência exata de stdout com o formato esperado. Cobriu mídia inadequada, plano inválido, divergência de hash ou de disco, concorrência, falha na implantação, `SIGTERM`, sucesso e falha de desmontagem. O registro está em `artifacts/prata-engine-v0.2/core-executor-events.txt`. O ensaio completo com o novo protocolo em uma instalação real pela interface permanece pendente.

## Lista de tarefas atualizada

### v0.1 · PoC visual

- [x] Concluir o Installer e a prévia do Setup, validar a composição e preservar as 56 [referências aprovadas](prata-installer-v0.1.md#validação-de-encerramento--05122026).

### v0.2 · Instalador funcional

- [x] Expor o inventário do Engine e usar os discos reais na interface.
- [x] Ligar a revisão a `Prepare` e invalidar planos expirados ou substituídos.
- [x] Ligar a confirmação a `StartTest` e exercitar o agente Polkit no Plasma Wayland instalado.
- [x] Preparar a entrada interna do executor com validação de plano, pipe de credenciais e lock compartilhado.
- [x] Validar a execução direta em VMDK vazio, incluindo recusa sem gravação, instalação, boot sem ISO e credenciais de QA.
- [x] Emitir e testar fases, erros e conclusão no executor Core.

**Próxima tarefa executável · 02.1.** O leitor de eventos e a política podem ser testados com fixtures enquanto se prepara a sessão live gráfica e se aprova a chave oficial. Os números identificam tarefas pendentes e a coluna de aceite descreve a evidência esperada para fechar cada uma.

| ID | Tarefa | Aceite |
| --- | --- | --- |
| 02.1 | Ler os eventos do executor no Rust | Testes com saída simulada aceitam as fases na ordem do contrato. O Engine reconhece sucesso somente com `done` e código de saída zero. Versão desconhecida, sequência inválida, EOF sem evento terminal e saída não zero nunca resultam em sucesso. |
| 02.2 | Adicionar ação Polkit específica para gravação | A ação exige autenticação administrativa de uma sessão local ativa e permite negar ou cancelar. Testes com Polkit simulado provam que `StartTest` continua somente leitura e que uma autorização de simulação não libera gravação. |
| 02.3 | Gerar o pacote de confiança oficial da Core | A partir do fingerprint aprovado pelo responsável pela release, o empacotador existente produz somente chaveiro público, referência e assinatura oficial. A saída valida a referência da mídia e recusa chave divergente ou referência alterada. |
| 02.4 | Exercitar Polkit no live gráfico de QA | Em sessão Plasma/KWin/Wayland local e ativa de uma VM, o diálogo real permite autenticar, negar e cancelar uma simulação. Os resultados correspondem às três ações e os contadores de escrita do destino ficam inalterados. |
| 02.5 | Ligar o Engine ao executor autorizado | Com a ação de 02.2, o Engine autentica a mídia e revalida identidade, capacidade, sequência e elegibilidade do disco dedicado vazio antes do lançamento. O launcher de teste comprova execução única e que plano expirado, pertencente a outro cliente, já consumido ou destino trocado impedem o lançamento. Credenciais de QA chegam por pipe e não aparecem em argumentos, eventos ou logs. |
| 02.6 | Expor fases e resultado no D-Bus | Em barramento descartável com executor simulado, o cliente que iniciou a instalação acompanha as fases e recebe um único resultado final. Outro cliente não pode comandar a operação. Perda do serviço ou resultado indeterminado aparece explicitamente. |
| 02.7 | Ligar a revisão e o progresso à interface | O Qt Quick Test cobre confirmação, bloqueio de envio duplicado, progresso, sucesso, recusa, cancelamento de autenticação e falha com o serviço de teste. Em 640 × 360, revisão e progresso são utilizáveis por teclado. A composição aprovada é preservada. |
| 02.8 | Validar instalação offline pela interface | Com o pacote oficial de 02.3 e a ligação de 02.5 a 02.7, iniciar em UEFI sem rede e instalar em VMDK novo. Registrar GPT, ESP e Btrfs esperados, conclusão na interface, boot K1 sem ISO e acesso com as credenciais temporárias de QA. |
| 02.9 | Validar recusas pela interface | Em VM descartável, testar confirmação errada, disco inelegível ou trocado, assinatura inválida e recusa ou cancelamento de autenticação. O executor permanece inativo e os contadores de escrita do destino ficam inalterados. |
| 02.10 | Validar interrupção após o início da gravação | Interromper durante a implantação em VMDK descartável. A interface não anuncia sucesso, as montagens são limpas e o lock é liberado. Uma nova tentativa recusa o disco já particionado e o procedimento de recuperação registra o estado resultante. |

### v0.3 · ISO Full

| ID | Tarefa | Aceite |
| --- | --- | --- |
| 03.1 | Validar o payload Full no Engine e no executor | A mesma instalação offline aceita a referência assinada e o manifesto da Full. Testes comprovam a recusa, antes de gravar, de payload adulterado, referência de outra edição ou disco abaixo do requisito da Full. |
| 03.2 | Empacotar Installer, Engine e confiança na Full | A build da Full inclui os binários, o serviço e a configuração D-Bus, a ação Polkit e a referência oficial assinada do payload Full. O manifesto e o SHA-256 da ISO ficam registrados. |
| 03.3 | Inicializar o Installer no live da Full | Em uma VM independente da Builder, a Full inicia em UEFI e abre o Installer no Plasma Wayland. A interface alcança o Engine e a própria mídia aparece protegida. |
| 03.4 | Instalar a Full offline e validar o primeiro boot | Com rede desligada, a interface instala a Full em disco vazio. Sem a ISO, o sistema inicia pelo bootloader instalado e alcança o Plasma, com o manifesto da edição Full conferido. |
| 03.5 | Confirmar a regressão da Core | A ISO Core publicada mantém o SHA-256 original, inicia em UEFI e conclui a instalação offline pelo fluxo previsto para a edição. O destino inicia sem a mídia. |
| 03.6 | Confirmar a regressão da Recovery e inspecionar a ESP | A ISO Recovery publicada mantém o SHA-256 original e restaura `@root` e a ESP em clone descartável, preservando `@home`. Registrar `fsck.fat -n` com a ESP desmontada antes e depois e o boot após restauração. Se o marcador reaparecer, documentar a origem quando identificada e o impacto no aceite da release. |

### v1.0 · Prata Setup, SDDM e estabilização

| ID | Tarefa | Aceite |
| --- | --- | --- |
| 1.0.1 | Criar a primeira conta pelo Prata Setup | O Setup valida os campos e cria a conta com diretório pessoal e permissões esperadas. A senha não aparece em logs ou argumentos. Testes de erro e retomada comprovam que a falha não duplica a conta nem marca o Setup como concluído. |
| 1.0.2 | Integrar o Setup ao primeiro boot e ao SDDM | Uma instalação recém-concluída inicia no Setup antes do primeiro login e cria a conta durante esse fluxo. Uma falha permite retomar, e a conclusão devolve o controle ao greeter. O Setup deixa de aparecer depois de reiniciar. A instalação da release dispensa as credenciais temporárias de QA. |
| 1.0.3 | Validar o primeiro login real | No greeter do SDDM, a senha criada no Setup autentica a conta e abre uma sessão Plasma Wayland local. O diretório pessoal é gravável e o login continua funcional após reiniciar. |
| 1.0.4 | Revalidar acessibilidade e renderização | No snapshot Gentoo fixado, testar Installer e Setup em Plasma/KWin/Wayland com renderização por software e acelerada. Em 640 × 360, todos os campos da conta ficam visíveis ao navegar por Tab e Shift+Tab, e foco, validação, erros e ações desabilitadas permanecem distinguíveis. |
| 1.0.5 | Revalidar a referência visual | O comparador oficial passa contra as 56 golden screenshots preservadas. Se uma correção funcional ou de acessibilidade exigir diferença visual, registrar a evidência e obter aprovação específica antes de atualizar a referência. |
| 1.0.6 | Fechar a matriz e registrar a release | O relatório reúne versões, evidências dos testes de instalação, falhas, recuperação e primeiro login, limitações restantes e resultados da regressão visual. Critérios pendentes ficam identificados no relatório e impedem declarar a v1.0 concluída. |
