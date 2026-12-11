# Execução nativa da homologação do instalador

Use o checkout limpo da branch `codex/live-installer-qa`. A revisão de receita autorizada é `6a014ee`. O lançador aceita descendentes com mudanças na homologação e verifica que a receita de mídia e instalação permanece igual. Ele registra o commit efetivo no log.

## Reempacotamento e preparação

No terminal nativo do operador, confira a swap. Se estiver inativa, reative apenas o arquivo existente apontado pelo [diário do RUN](build-2026-12-09-10.md). A verificação nativa de 11 de dezembro de 2026 encontrou o BUILD_ROOT gravável, `/dev/kvm` disponível para root e swap inativa. A autenticação `sudo` exige o terminal do operador.

```bash
swapon --show
# Execute apenas se a swap anterior estiver inativa e o arquivo existir.
sudo test -f /var/tmp/prata-swap/swapfile && sudo swapon /var/tmp/prata-swap/swapfile
swapon --show
```

Inicie uma sessão tmux. Use o diretório GnuPG original da release e o bundle EFI autenticado se `ukify`, `sbverify` e `sbsign` estiverem fora do PATH de root.

```bash
tmux new -s prata-iso-qa
cd /home/pabloap/Projects/PrataOS/.cache/live-installer-qa
export BUILD_ROOT=/mnt/prata-build
ops="$PWD/tests/personal"
run=fc47a513f623.RIUBwCTb
read -er -p 'Diretório GnuPG original da release: ' release_home
read -er -p 'TOOLS_ROOT autenticado (vazio se as ferramentas autenticadas estão no PATH de root): ' tools
sudo env "BUILD_ROOT=$BUILD_ROOT" bash "$ops/native-installer-qa.sh" \
    "$run" /root/prata-signing-backup.npEIymkC "$release_home" "${tools:-}"
```

Se usar o PATH de root, omita o último argumento ou deixe em branco. O procedimento requer BUILD_ROOT Btrfs privado em modo leitura e gravação, swap de 32 GiB já ativa, KVM e arquivos OVMF compatíveis. Com caminhos OVMF personalizados, passe `OVMF_CODE=/caminho/arquivo` e `OVMF_VARS=/caminho/arquivo` no `sudo env` em todas as chamadas. Confira com `swapon --show` antes de iniciar. Se a swap não estiver ativa, restaure a configuração de 32 GiB já autorizada no host antes de rodar o lançador. O lançador usa o GnuPG com o terminal interativo e limpa a cópia restaurada das chaves em `/run` ao sair. O backup cifrado e o chaveiro original ficam sob o controle do operador. Guarde o caminho `NATIVE_QA`, `REPACK_INSTALADOR=OK CANDIDATE=...` e o `QA_ROOT` de `QA_PREPARADO=OK`.

A nova candidata fica em área privada de reempacotamento. Sua geração reutiliza o kernel K0 e o Target autenticado com K3/K0, rEFInd e módulos assinados. As ISOs são reconstruídas com novos SquashFS, árvores dm-verity, initramfs e UKIs. O reempacotamento não chama o Portage, nem constrói kernels ou módulos. Reserve 15 a 30 minutos para essa fase, de 45 a 90 minutos para a matriz geral e mais 15 a 30 minutos para o Ventoy, conforme I/O e interação.

## Auditoria e retomada do reempacotamento

A interrupção após a verificação EFI foi reproduzida na instrução `params=...`, linha 94 de `build/repack-live-installer.sh` em `1ce2f47`. A seção PE `.cmdline` não precisa terminar em newline. O pipeline removia o NUL e repassava a linha sem delimitador ao `read`, que retornava 1 no EOF. O leitor corrigido aceita o terminador PE, entrega uma linha completa ao parser existente e rejeita dados após o primeiro NUL. O wrapper Dracut e a linha de comando assinada da mídia continuam iguais.

Este comando de auditoria só lê os logs e os metadados. Sem argumento seleciona a sessão nativa mais recente e informa a tentativa vinculada a ela. Para escolher outra sessão, acrescente o caminho `NATIVE_QA`.

```bash
sudo env BUILD_ROOT=/mnt/prata-build bash tests/personal/audit-installer-repack.sh
```

Procure `CAUSA_CONFIRMADA=...` e `CHAVES_TEMPORARIAS_AUSENTES=OK`. O segundo marcador verifica a ausência do diretório específico registrado na sessão. A inspeção nativa após a falha encontrou zero diretórios `prata-signing.*` no `/run` em tmpfs. O novo lançador também registra se removeu os arquivos privados e confirmou a ausência do diretório na saída normal ou com erro. Cada fase do reempacotamento registra contexto e, em falha inesperada, número da linha e código de saída, sem imprimir comandos expandidos.

**Somente após autorização para retomar**, use as variáveis definidas na seção de execução nativa. Informe como `previous` o `REPACK_ROOT` mostrado pela auditoria:

```bash
read -er -p 'REPACK_ROOT da tentativa interrompida: ' previous
sudo env "BUILD_ROOT=$BUILD_ROOT" "PRATA_REUSE_REPACK=$previous" \
    bash "$ops/native-installer-qa.sh" "$run" /root/prata-signing-backup.npEIymkC \
    "$release_home" "${tools:-}"
```

A retomada cria uma área nova e mantém as tentativas interrompidas intactas. Use o `REPACK_ROOT` da tentativa que chegou à fase de geração da mídia assinada. Se a retomada partiu de `4548f46`, o log confirma que o ambiente temporário de assinatura foi removido com `CHAVES_TEMPORARIAS_REMOVIDAS=OK`.

A falha seguinte em `secure-boot-media.sh:13` ocorreu porque o build normal exporta `base` a partir de `personal-build.sh` e o reempacotador chama o gerador diretamente. O gerador agora resolve `BUILD_ROOT` e o caminho do RUN no próprio processo, exige que o RUN esteja dentro do build e recusa uma chave localizada nessa árvore. A passagem de `run` ao Dracut também tem validação explícita. As opções de K0, K3, assinatura e dm-verity permanecem iguais.

Se a tentativa registrou uma raiz Live, a retomada faz uma cópia CoW para o novo diretório. Em um namespace de montagem privado, monta a ISO autenticada e o SquashFS em somente leitura, verifica dm-verity e aplica somente os ajustes do instalador em um overlay descartável. Compara a raiz copiada com essa referência, incluindo conteúdo byte a byte, tipo, modo, propriedade, links, ACLs e atributos estendidos. Os horários dos arquivos ficam fora da comparação. Antes de assinar, confere novamente o kernel e o payload Target.

- `RAIZ_LIVE_REUTILIZADA=OK` indica que a raiz configurada foi aceita. A extração e a aplicação das configurações nessa raiz são dispensadas.
- `RAIZ_LIVE_REUTILIZADA=RECUSADA` guarda a cópia divergente para auditoria e reconstrói somente a raiz Live a partir da ISO autenticada. Consulte `logs/live-root-diff.txt`.
- Com `rsync` ausente, a retomada pode reutilizar a extração da ISO anterior, se completa e byte a byte idêntica ao original. Erros de montagem ou de validação encerram a tentativa com diagnóstico. Após revisar o erro, deixe de informar `PRATA_REUSE_REPACK` para seguir o caminho de extração autenticada.

A montagem comparativa requer OverlayFS no host e acesso aos dispositivos de loop para o namespace privado. Os testes locais cobrem o contrato do ambiente e a comparação em arquivos descartáveis. A montagem da ISO real e o reaproveitamento da raiz anterior ainda precisam ser confirmados na execução nativa.

## Matriz principal

Defina `qa` com o valor impresso, usando o mesmo usuário nativo que abriu o tmux.

```bash
read -er -p 'QA_ROOT produzido pelo lançador: ' qa
viewer=$(mktemp -d "/run/user/$(id -u)/prata-qa.XXXXXXXX")
prataqa() { sudo env "BUILD_ROOT=$BUILD_ROOT" bash "$ops/candidate-vm-qa.sh" "$@"; }
prataqa live "$qa" "$viewer"
```

Abra o comando `vncviewer` exibido pelo lançador em outro terminal gráfico. Execute os casos um por vez. Para `capture` e `record-console`, use um segundo terminal com as mesmas variáveis e função. Na VM, monte o CD auxiliar como indicado na [matriz geral](qa-candidato.md).

| Caso | Prova e comandos |
| --- | --- |
| Live | Rode `qa-guest.sh live` na sessão GNOME. O script exige Secure Boot ativo, lockdown, assinatura obrigatória, mapper verificado, hostname PrataOS, atalho único e recusa do `pkexec` genérico. Capture com `prataqa capture "$qa" live`. |
| Recovery | Rode `prataqa recovery "$qa" "$viewer"` e depois `qa-guest.sh recovery` no console da VM. O script verifica também a tabela e o estado do mapper dm-verity. |
| UKI alterada e revogada | Use `prataqa tampered "$qa" "$viewer"` e `prataqa revoked "$qa" "$viewer"`. Para uma rejeição visível sem prova serial, capture com `prataqa capture "$qa" tampered` ou `revoked` e transcreva a mensagem com `prataqa record-negative "$qa" tampered` ou `revoked`. |
| SquashFS adulterado | Use `prataqa verity-tampered "$qa" "$viewer"`. A ISO de teste reaproveita a UKI assinada e altera um byte no SquashFS. Capture a mensagem de corrupção dm-verity no console com `capture` e registre-a com `record-negative`, ambos com o argumento `verity-tampered`. A preparação também registra a recusa do Target adulterado em `payload-negative.log`. |
| Disco vazio e teclado | Use `prataqa install "$qa" "$viewer"` e selecione `br` no instalador. Confira uma tecla ABNT2 e capture o plano com `prataqa capture "$qa" summary` antes de confirmar. Ao terminar, capture `calamares`, rode `qa-guest.sh install br` e capture `install`. |
| Espaço GPT livre | Use `prataqa install-dual "$qa" "$viewer"`. Capture `dual-summary` e cancele na primeira VM. Após desligar, rode `prataqa check-dual "$qa" unchanged`. Abra novamente `install-dual`, instale, capture `dual-calamares`, desligue e rode `prataqa check-dual "$qa" installed`. |
| Primeiro login e rEFInd | Inicie `prataqa k3 "$qa" "$viewer"` e capture `k3` no menu rEFInd. Na sessão GNOME do primeiro login, rode `qa-guest.sh keyboard br` como usuário instalado e capture com `prataqa capture "$qa" keyboard`. Com root na VM, rode `qa-guest.sh k3`. Depois repita o ensaio de boot com `k0` e rode `qa-guest.sh k0`. |

Se o OCR não declarar o marcador, use `prataqa record-console "$qa" live`, `install` ou `keyboard` e confira a captura. Para os casos negativos, a mensagem explícita é indispensável. Tempo limite isolado não aprova um teste.

## Ventoy Normal em USB virtual

Use o pacote Linux Ventoy 1.1.19 obtido pelo canal oficial. O lançador exige SHA-256 `7eaa775fc5ecaef75ee81b5f0e98c976560db8e1d4032190ea8d70144da1e4a9`. Obtenha o DER **Microsoft UEFI CA 2023** para aplicações de terceiros no repositório oficial da Microsoft. O lançador confere o fingerprint publicado e usa esse certificado público apenas na cópia OVMF. [Ventoy](https://www.ventoy.net/en/download.html) · [DER Microsoft UEFI CA 2023](https://github.com/microsoft/secureboot_objects/blob/main/PreSignedObjects/DB/Certificates/microsoft%20uefi%20ca%202023.der)

No host nativo:

```bash
prataqa ventoy-setup "$qa" "$viewer" /caminho/ventoy-1.1.19-linux.tar.gz
```

Somente no console da Recovery **dessa VM**, execute os comandos abaixo. O lançador QEMU criou um USB QCOW2 descartável e conectou as duas ISOs como drives virtio somente leitura. O script do guest exige esse dispositivo USB virtual com serial exato e recusa um disco que já tenha partições.

```bash
mkdir -p /mnt/prata-vtoy-qa
mount -o ro,nodev,nosuid,noexec /dev/disk/by-label/PRATA_VTOY_SETUP /mnt/prata-vtoy-qa
bash /mnt/prata-vtoy-qa/qa-ventoy-guest.sh
poweroff
```

O resultado esperado é `PRATA_QA_VENTOY_USB=OK version=1.1.19 policy=1`. Com a VM parada:

```bash
prataqa ventoy-trust "$qa" "/caminho/microsoft uefi ca 2023.der"
prataqa ventoy "$qa" "$viewer"
```

Se a primeira partida pedir registro da chave Ventoy no MOK, faça-o na interface OVMF dessa VM, pelo certificado incluído no USB virtual. Escolha `Prata-valid.iso` e **Normal**. Rode `qa-guest.sh ventoy` na Live para comprovar o loop aberto a partir do USB e o mapper verificado. Capture com `prataqa capture "$qa" ventoy` e, se necessário, `record-console`. Desligue a VM. Em seguida:

```bash
prataqa ventoy-tampered "$qa" "$viewer"
```

Escolha `Prata-invalid.iso` e **Normal**. O caso usa uma cópia das mesmas variáveis OVMF do teste positivo. Exija rejeição explícita da UKI alterada e registre com `capture` e `record-negative`, ambos com o argumento `ventoy-tampered`. A política estrita é necessária porque o comportamento padrão do Ventoy pode ignorar a verificação de EFI. [Política do Ventoy](https://github.com/ventoy/Ventoy/blob/master/SecureBoot.md)

## Registro e publicação

```bash
prataqa report "$qa"
```

O relatório exige os marcadores de aceitação/rejeição, os hashes dos insumos e as evidências da instalação, do teclado, da preservação GPT e de Ventoy. Guarde `session.log`, `repack.log`, `candidate-verification.log` e os resultados por VM. Os casos de boot e instalação das ISOs ficam pendentes até esses resultados existirem. A promoção continua separada.

## Verificações no checkout

Em 11 de dezembro de 2026 a suíte local passou com 11 testes Python e os controles shell de payload, recuperação, arquivamento, Ventoy e PE. Em arquivos descartáveis, o QMP confirmou o backend USB somente leitura e a preparação OVMF manteve os certificados de confiança e revogação ao acrescentar uma CA sintética. O controle de ESP preservou o catálogo El Torito e a área de sistema da ISO sintética. Esses resultados cobrem os mecanismos de ensaio. A autenticação da nova release e os testes das ISOs reais precisam dos registros produzidos no terminal nativo.
