# Homologação virtual de uma candidata

> Registro histórico dos ensaios de candidatas assinadas. Para o procedimento atual, use a [matriz do Calamares](qa-calamares.md).

Use uma sessão nativa autorizada. O host precisa de QEMU/KVM, OVMF Secure Boot e um visualizador VNC com suporte a socket Unix, como `vncviewer`. Para leitura automática do console da Live, disponibilize `tesseract` com idioma `eng` ou confira a captura visualmente. Use o `TOOLS_ROOT` autenticado da preparação. O script usa o certificado público da candidata e gera chaves descartáveis para as cópias das variáveis OVMF.

```bash
ops="$PWD/tests/personal"
run=RUN_DA_CANDIDATA
export BUILD_ROOT=/caminho/privado/btrfs
tools=/caminho/do/diretorio-de-ferramentas
sudo env "BUILD_ROOT=$BUILD_ROOT" bash "$ops/candidate-vm-qa.sh" prepare "$run" "$tools"
```

Anote o `QA_ROOT` que sair com `QA_PREPARADO=OK`. A preparação verifica toda a release com o fingerprint fixado e extrai as mídias separadamente. Confere dm-verity com o hash da UKI assinada e exige falha para uma cópia do SquashFS com um byte alterado. Prepare espaço para a maior extração, um QCOW2 de instalação e dois overlays. O limite virtual do QCOW2 é de 100 GiB e a ocupação física cresce com as gravações.

```bash
qa="$BUILD_ROOT/secure-boot-qa.XXXXXXXX"
viewer=$(mktemp -d "/run/user/$(id -u)/prata-qa.XXXXXXXX")
tmux -L prata-qa new-session -s prata-live \
    sudo env "BUILD_ROOT=$BUILD_ROOT" bash "$ops/candidate-vm-qa.sh" live "$qa" "$viewer"
```

Se o terminal já estiver dentro de um tmux do operador, execute os comandos `sudo env "BUILD_ROOT=$BUILD_ROOT" bash` diretamente no tmux. O lançador usa `SUDO_UID` do operador para conceder acesso somente ao socket do console. Abra `vncviewer "$viewer/live.sock"` em outro terminal gráfico. A mesma forma de execução vale para os modos `recovery`, `revoked`, `tampered`, `install`, `k3` e `k0`. Execute um caso por vez e aguarde a VM encerrar para iniciar o próximo.

## Live e Recovery

Na Live, abra um Terminal na sessão gráfica. Monte o CD **PRATA_QA_HELPER** pelo gerenciador de arquivos ou:

```bash
udisksctl mount -b "$(readlink -f /dev/disk/by-label/PRATA_QA_HELPER)"
bash "/run/media/live/PRATA_QA_HELPER/qa-guest.sh" live
```

Use o ponto de montagem exibido se for diferente. O verificador da Live usa efivarfs, a linha de comando assinada e o dispositivo somente leitura em sysfs. Na Recovery, o console root verifica também a tabela e o estado do mapper. Na Recovery e no sistema instalado, monte o auxiliar sem execução e chame Bash:

```bash
mkdir -p /mnt/prata-qa
mount -o ro,nodev,nosuid,noexec /dev/disk/by-label/PRATA_QA_HELPER /mnt/prata-qa
bash /mnt/prata-qa/qa-guest.sh recovery
```

Com o resultado da Live visível no Terminal, capture no host:

```bash
sudo env "BUILD_ROOT=$BUILD_ROOT" bash "$ops/candidate-vm-qa.sh" capture "$qa" live
```

Se o OCR estiver indisponível ou falhar, confira visualmente a captura e use `sudo env "BUILD_ROOT=$BUILD_ROOT" bash "$ops/candidate-vm-qa.sh" record-console "$qa" live`. O mesmo procedimento aceita `install` para a evidência após a instalação.

As VMs negativas testam a ISO Live autêntica com o certificado em dbx (`revoked`) e uma cópia da UKI Live adulterada com a confiança original (`tampered`). O lançador exige mensagem explícita de rejeição do OVMF na serial. Se o firmware só mostrar a mensagem na tela, o caso fica pendente de revisão do console. Tempo limite sozinho não aprova um caso.

## Calamares e primeiro boot

1. Inicie `install`, abra o Calamares e use credenciais descartáveis de VM. Selecione o disco virtual `PRATA_QA` e escolha teclado e particionamento nas telas do Calamares. Confira as operações e confirme a gravação no resumo.
2. Na tela final do Calamares, capture no host com `sudo env "BUILD_ROOT=$BUILD_ROOT" bash "$ops/candidate-vm-qa.sh" capture "$qa" calamares`. Feche o instalador sem reiniciar, execute `bash /run/media/live/PRATA_QA_HELPER/qa-guest.sh install` e capture com `capture "$qa" install`. Encerre a VM pelo menu de desligamento.
3. Inicie `k3` sem ISO de instalação. Quando o menu rEFInd aparecer, pressione uma seta para interromper o contador, capture com `capture "$qa" k3` no host e selecione **PrataOS K3** na VM. Entre com o usuário criado e use um shell root para montar o CD auxiliar e executar `bash /mnt/prata-qa/qa-guest.sh k3`. Desligue.
4. Repita em `k0` e selecione **PrataOS K0 (Recovery)**. Monte o CD auxiliar e rode o verificador com argumento `k0`. Os dois casos verificam a release efetivamente iniciada, Btrfs, a ESP e as assinaturas e hashes das cópias EFI instaladas.

```bash
sudo env "BUILD_ROOT=$BUILD_ROOT" bash "$ops/candidate-vm-qa.sh" report "$qa"
```

Confira as capturas da conclusão do Calamares e do menu rEFInd junto com a saída de `report`. O relatório reúne a evidência virtual. Os ensaios de TPM/BitLocker, Windows e NVIDIA no hardware continuam separados.

## Preservação de um disco de dual boot virtual

Use `install-dual` no mesmo formato de `install`. Ele cria um arquivo esparso de 64 GiB com GPT, uma ESP FAT32 sintética e uma partição de dados. Identifique o disco `virtio-PRATA_QA_DUAL` e escolha criar em espaço GPT livre. Na primeira sessão, cancele no Resumo e desligue a VM. Rode:

```bash
sudo env "BUILD_ROOT=$BUILD_ROOT" bash "$ops/candidate-vm-qa.sh" check-dual "$qa" unchanged
```

Abra `install-dual` novamente e conclua a instalação, confirmando o plano de setores e as duas formatações. Feche a VM e rode:

```bash
sudo env "BUILD_ROOT=$BUILD_ROOT" bash "$ops/candidate-vm-qa.sh" check-dual "$qa" installed
```

O verificador compara os metadados das partições anteriores e o SHA-256 de todo o conteúdo de cada uma. Exige GPT idêntica fora das novas entradas e prova que as duas partições novas têm os filesystems previstos. Guarde o resumo e as telas finais com o relatório. A ESP sintética permite comprovar a preservação dos dados. O boot Windows e o BitLocker exigem evidência separada.
