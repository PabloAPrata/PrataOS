# QA e recuperação

## Restauração antes de tuning

Registre estado do disco, ESP e NVRAM com `make inventory`. Na sessão nativa, faça snapshots Btrfs somente leitura de `@` e, se necessário, `@home`. Exporte com `btrfs send` para armazenamento autorizado fora do NVMe. Guarde Portage, configuração K0, binários e módulos, initramfs e uma cópia verificável da ESP Gentoo. Registre hashes em destino separado.

Valide no hardware com a mídia de recuperação e um alvo descartável autorizado. Se o operador escolher ensaio virtual, use um disco independente. Monte o nível superior por `subvolid=5`, receba o backup em área descartável e crie uma cópia gravável para o ensaio. Monte `@`, `@home`, `@log` e `@cache` nos pontos de destino. Confira UUID e entradas K0, inicialize e comprove primeiro login. Confirme que a EFI Windows permaneceu selecionável e que os hashes anteriores continuam válidos.

## Calamares offline

Para candidatas assinadas, use a [matriz QEMU/KVM e OVMF versionada](qa-candidato.md), com logs e capturas vinculados ao candidato. O procedimento GRUB abaixo descreve a rota legada. A validação física de Secure Boot continua específica da workstation, Windows, TPM e BitLocker.

A prioridade do operador é validar nesta máquina física. Faça ensaios de gravação em dispositivo ou área Linux descartável autorizada, com a recuperação já verificada. Para ensaio virtual opcional, `tests/personal/boot-vm.sh bios ISO NOVO_DIRETÓRIO` abre uma VM sem rede e com disco descartável. Use `uefi` com `OVMF_CODE` e `OVMF_VARS` para instalar. O caso de ESP Windows demanda disco separado e comparação de hashes antes/depois em destino seguro.

O candidato oferece GPT em disco vazio ou usa duas partições GPT preparadas sem filesystem, com ESP dedicada. A confirmação final exige digitar o identificador por `/dev/disk/by-id`. O modo preparado recebe PARTUUID, confirma que ambas são do disco escolhido e formata somente essas duas partições. LUKS2 ainda exige integração e ensaio próprios. O hook GRUB grava o caminho de boot de fallback na ESP recém-formatada e mantém a NVRAM sob controle do operador.

Valide boot BIOS Live, instalação UEFI offline, adulteração da carga, rejeição da mídia de origem, confirmação incorreta, cancelamento, falha após particionamento e primeiro login. Confira pt-BR, teclado Internacional com cedilha, ortografia e os aplicativos pedidos. Teste uma atualização a partir dos binpkgs, restauração Btrfs e boot Windows. Verifique as versões, ABI32 e o initramfs para o UUID novo. A mídia de recuperação da receita contém ambiente K0 para inspeção e reparo.

Para avaliar systemd-boot, monte uma árvore de ensaio com `build/stage-systemd-boot.sh` e teste em alvo descartável com duas ESPs. Registre `BootOrder` antes e depois de uma seleção única. No hardware, qualquer alteração de ESP/NVRAM e cada reinício de ensaio exigem a autorização prevista no plano.

## Dual boot e compatibilidade das mídias

O objetivo atualizado é [rEFInd pós-instalação](dual-boot-refind.md), com Windows padrão, PrataOS via GRUB em segundo lugar e ESPs independentes. Antes de formatar discos, validar ambas as ISOs em VM UEFI e exportar artefatos/backups para armazenamento externo verificável. Ensaiar cada carregador isolado, timeout, BootOrder e recuperação, considerando Secure Boot e BitLocker. Nenhuma alteração física decorre da documentação.

Para o RUN híbrido, verificar a procedência e assinatura dos binários oficiais, flags/ABI, ausência de cache Zen 3 e compatibilidade da mídia sem depender de AVX2/Zen 3. Testar renderer, rede e armazenamento, incluindo a rota de software e Nouveau. Não confundir boot genérico da mídia com compatibilidade do payload Zen 3. [Diário e gates](build-2026-12-09-10.md).

## Evidência física

- Bluetooth: examine `journalctl -b -u bluetooth`, `rfkill`, `btmgmt info`, `bluetoothctl show` e `btmon`; registre arquivo de firmware em cold boot e cinco ciclos de pareamento/reconexão/suspensão. Valide Xbox USB e Bluetooth por modelo.
- Áudio, Keyring e TPM: faça cinco ciclos de login/logout, reproduza PipeWire com `coredumpctl info` e símbolos, verifique PAM/Secret Service e compare a regra TPM ao `CONTENTS` do mesmo systemd. Teste analógico, microfone e HDMI.
- Gráficos: compare K0/Nouveau, K0/NVIDIA, K2/NVIDIA e K3/NVIDIA em estágios separados. Confirme módulo pela versão, `nvidia-smi`, Vulkan 32/64 bits, EGL, XWayland, renderer do Mutter, 144 Hz e VRR, PCIe e temperatura sob carga.
- CUDA: fixe toolkit, driver, compilador, lock Python e commit llama.cpp. Rode `deviceQuery` e kernel testado com `sm_120`; execute operações reais PyTorch e `llama-bench`. Correlacione Blender CUDA/OptiX e saída FFmpeg NVENC/NVDEC com a GPU real. Verifique WebRender e decodificação pelo `about:support` do Firefox.
- Firmware: registre CPPC, ReBAR, Above 4G, timings de RAM, PBO e CO. Mudança experimental depende de aprovação específica e perfil UEFI anterior.

## Promoção

Execute um segundo build limpo e compare CPVs, USE/ABI, configuração efetiva e conteúdo lógico. Registre diferenças justificadas de metadados e `kernelrelease`. O relatório QA é JSON com `manifest_sha256` igual à soma de `SHA256SUMS` e `passed` contendo a localização de evidência para cada gate de `build/promote-personal.sh`. Assine o relatório com a chave da release. `make promote RUN=<RUN> QA_REPORT=<arquivo>` verifica o vínculo e publica o conjunto em `BUILD_ROOT/releases`. Mantenha a última release assinada até passar os ensaios.

Para candidatos com `SECURE_BOOT=signed`, acrescente os gates de OVMF, integridade de mídia, validação de módulos e dual boot com Windows, TPM 2.0 e BitLocker. [Matriz Secure Boot](secure-boot.md#evidência-e-gates)
