# UEFI Secure Boot no Personal Performance

O modo `SECURE_BOOT=signed` constrói Live e Recovery UEFI assinadas e instala rEFInd, K3 e K0 em uma ESP dedicada. Cada UKI reúne systemd-stub, kernel, microcódigo e initramfs, além da linha de comando autenticada. O modo `off` mantém a receita GRUB para as mídias e destinos legados.

| Cadeia | Verificação |
| --- | --- |
| Live e Recovery | O firmware valida a UKI K0. O initramfs monta o SquashFS por dm-verity usando o hash raiz embutido na UKI. A Live também checa a assinatura GPG do payload antes da escrita. |
| PrataOS instalado | O firmware valida o rEFInd e a UKI escolhida. K0 exige as assinaturas Gentoo. K3 exige assinaturas dos módulos e confia no certificado incorporado durante a compilação. O Btrfs instalado permanece gravável e não tem verificação integral por dm-verity. |
| Windows 11 | rEFInd chama o Windows Boot Manager original em sua própria ESP. A entrada UEFI direta continua disponível. A confiança e as revogações seguem o firmware e os mecanismos Microsoft/OEM. |

## Insumos e reuso

1. Autentique os binários x64 de rEFInd e systemd-stub antes de fornecer seus caminhos. Use versões mantidas e compatíveis com o firmware e suas revogações. O preflight fixa os hashes no RUN. O Gentoo disponibiliza o stub e o ukify pela configuração `sys-apps/systemd[boot,ukify]` em versões com essas opções. Prepare no host também sbsigntools, cryptsetup/veritysetup, mtools, dosfstools e xorriso.
2. Use chaves RSA separadas para EFI e módulos e certificados X.509 PEM. Guarde os backups cifrados em mídia offline. Disponibilize ao assinador apenas durante o uso, por exemplo em um diretório root:0700 no tmpfs de `/run`, com arquivos root:0600. Assine em host de confiança. Preserve a chave GPG da release como terceira identidade. O fluxo usa chaves PEM locais e não integra HSM ou PKCS#11.
3. Forneça `SECURE_BOOT=signed`, `SB_EFI_CERT`, `SB_EFI_KEY`, `SB_MODULE_CERT`, `SB_MODULE_KEY`, `SB_STUB` e `SB_REFIND` no ambiente privado de build. Use um RUN novo e mantenha o mesmo par de certificados desde o preflight até a ISO. Apenas certificados e binários EFI de entrada são copiados para o RUN. O objeto K3 tem uma chave efêmera do Kbuild removida após a compilação. Nunca publique a árvore de objetos, o diretório privado ou logs de um shell com rastreamento ativo durante a assinatura.
4. Use opcionalmente `SB_REUSE_CANDIDATE=/caminho/do/candidato` para semear os GPKGs Zen 3 do target. O script exige manifesto autenticado pela chave da release, snapshot e flags compatíveis. O Portage ainda compara USE, dependências e ABI e pode compilar os pacotes que faltarem. O replay continua offline. Use o exportador de GPKGs para preparar as três árvores de entrada a partir da candidata autenticada. Use `SB_REUSE_LIVE` e `SB_REUSE_RECOVERY` para as entradas genéricas autenticadas de cada mídia. [Plano de migração e formato das entradas](secure-boot-migracao.md)
5. Reconstrua K3 e os módulos NVIDIA para o novo kernelrelease, respeitando a autorização da licença. As otimizações Zen 3, HZ, preempção, GPU e multilib continuam nos mesmos perfis. K0 e seus módulos Gentoo assinados são reutilizados. rEFInd e systemd-stub podem vir de binários verificados. A mudança de USE pode exigir recompilar systemd no target. sbsigntools, installkernel e cryptsetup são os outros componentes da seleção a resolver. Dracut, UKIs, SquashFS, árvores dm-verity e ISOs são gerados novamente. A UKI inicial K3 usa um initramfs portátil para permitir instalação offline sem chave. Atualizações K3 geradas no destino usam o modo host-only do Dracut. Meça o tempo de boot inicial além dos benchmarks de desempenho em execução.

Para provisionar as duas identidades PEM em uma estação de assinatura, dentro do diretório privado descrito acima:

```bash
umask 077
openssl req -new -x509 -newkey rsa:3072 -sha256 -days 1095 -nodes \
    -subj '/CN=PrataOS UEFI/' -keyout efi.key -out efi.pem
openssl req -new -x509 -newkey rsa:3072 -sha256 -days 1095 -nodes \
    -subj '/CN=PrataOS Kernel Modules/' -keyout module.key -out module.pem
openssl x509 -in efi.pem -outform DER -out efi.cer
openssl x509 -in efi.pem -noout -fingerprint -sha256
```

Compare a impressão digital antes de entregar `efi.cer` ao fluxo OEM. Guarde as chaves PEM sem senha somente na área de trabalho temporária do assinador. Cifre o backup antes de removê-lo dessa área.

Após reboot, restaure a mesma identidade EFI e de módulos em tmpfs. O backup esperado contém `signing-keys.tar.gpg` e `SHA256SUMS`; o tar cifrado guarda somente `efi.key`, `efi.pem`, `module.key` e `module.pem`. A chave GPG da release tem backup e diretório próprios. Para restaurar após a fase kernel:

```bash
bash build/restore-signing.sh "$RUN" "$BACKUP_ROOT" "$RELEASE_GNUPGHOME" "$TOOLS_ROOT"
```

Forneça `TOOLS_ROOT` quando usar um bundle autenticado. Sem ele, use ferramentas do PATH autenticadas pelo operador. Digite a senha no GnuPG do terminal nativo. A validação verifica o certificado e o par de cada chave, o backup cifrado e a identidade GPG da release. Use o caminho `PRIVATE_ENV` emitido no ambiente do build. Os scripts de recuperação retornam erro quando as identidades divergem.

## Firmware, Windows e instalação

Faça os backups descritos no plano de dual boot. Salve uma cópia da chave de recuperação BitLocker fora do computador e verifique que tem acesso a ela. Registre estado TPM 2.0/BitLocker, `SecureBoot`, `SetupMode`, ordem de boot, hashes das ESPs e o conteúdo de PK, KEK, db e dbx. Atualize e valide os certificados Microsoft pelo canal Microsoft/OEM. Considere Windows UEFI CA 2023, Microsoft Corporation KEK 2K CA 2023 e, quando aplicáveis à configuração existente, as autoridades UEFI e Option ROM de 2023. Documente também os certificados legados ainda presentes e todas as revogações.

Com autorização física específica, acrescente somente o certificado público PrataOS à **db** pelo mecanismo autenticado do OEM ou com uma atualização de apêndice autorizada pela KEK existente. Compare as listas de assinaturas antes e depois e exija que PK, KEK e dbx permaneçam iguais. Exija que a db antiga esteja integralmente contida na nova. Se o firmware só oferecer substituição geral ou exigir apagar chaves, interrompa o procedimento para esse firmware. Um certificado MOK sozinho não serve para a rota de confiança direta escolhida. A receita não grava variáveis EFI nem inclui utilitário de matrícula automática.

Atualização da db e passagem pelo rEFInd podem mudar as medições usadas pelo BitLocker. Planeje a janela com a chave de recuperação verificada. Qualquer suspensão temporária de protetores segue o procedimento Microsoft e a autorização do operador. Após o ensaio, confirme BitLocker ativo, boot direto e pelo rEFInd, estado Secure Boot e TPM no Windows. Nunca limpe o TPM para corrigir esse fluxo. O systemd-stub pode medir os componentes da UKI no TPM. A receita não sela chaves ao TPM nem altera a política PCR do Windows.

Inicie a Live assinada em modo UEFI com Secure Boot ativo. No Calamares, escolha o disco Linux confirmado por `/dev/disk/by-id`. Para particionamento preparado, use uma ESP própria vazia de pelo menos 1 GiB e uma única partição GPT root x86-64 de pelo menos 28 GiB no mesmo disco. O GUID da partição raiz é `4f68bce3-e8cd-4db1-96e7-fbcaf984b709`. A UKI usa descoberta GPT e o subvolume Btrfs `@`. Nenhuma chave privada é necessária no Calamares. O instalador verifica as três assinaturas EFI antes de publicar os arquivos na ESP de destino.

Para adicionar Windows, monte sua ESP separada somente para leitura e passe o caminho de montagem a `prata-configure-windows`. A ferramenta usa o PARTUUID e escreve a primeira entrada manual somente no `refind.conf` da ESP Linux. O Windows fica como padrão, seguido de PrataOS K3 e da opção K0 de recuperação. Valide o Windows Boot Manager direto pelo firmware e escolha o fallback Linux `EFI/BOOT/BOOTX64.EFI` para testar rEFInd. A ordem de boot definitiva é uma decisão física à parte.

## Atualizações, rotação e recuperação

Disponibilize, apenas durante a atualização aprovada, `/run/prata-signing/efi.key`, `module.key` e o binário `sign-file` proveniente da árvore Kbuild confiável. O hook do `kernel-install add` usa a política PrataOS e gera uma UKI com os módulos finais da versão. Se os drivers NVIDIA forem atualizados separadamente, execute `prata-update-uki KERNELRELEASE /boot/vmlinuz-KERNELRELEASE` depois de todos os módulos estarem instalados. Confira vermagic e compare as versões do kernel e do driver antes de assinar. Se as chaves estiverem indisponíveis, o hook falha e conserva a UKI atual. Faça nova tentativa com as chaves disponíveis. Atualizações do próprio rEFInd ou stub exigem uma entrada binária autenticada e uma nova assinatura EFI.

Mantenha espaço para a UKI nova e uma anterior por variante. O atualizador verifica a UKI candidata e a atual antes da substituição. Preserve os diretórios de módulos das versões anteriores e os backups da ESP. Uma substituição dos módulos com o mesmo kernelrelease requer backup separado desses módulos. Para recuperar, use a entrada K0 ou a mídia Recovery assinada e restaure ESP e Btrfs seguindo o roteiro de QA. Se o disco Linux falhar, selecione a entrada direta Windows.

Para girar a chave EFI, assine rEFInd, UKIs instaladas e ambas as mídias com a chave nova. Acrescente o novo certificado à db, com a mesma verificação de preservação. Valide tudo antes de remover o certificado anterior por procedimento aprovado pelo OEM. Em caso de comprometimento, a política de remoção ou revogação deve considerar mídia antiga e recuperação. A rotação da chave de módulos K3 exige um kernel com o novo certificado e os módulos correspondentes. Guarde uma rota K0 acessível até completar a troca.

## Evidência e gates

### Initqueue do primeiro candidato

O candidato `fc47a513f623.RIUBwCTb` chegou ao kernel no VMware e no hardware via Ventoy, mas parou enquanto o Dracut esperava `/dev/root`. A inspeção nativa registrou `UKI_REAL_WRAPPER_AFETADO=OK`, `INSPECAO_LIVE=OK` e confirmou que os drivers investigados estavam na UKI ou integrados ao K0. O wrapper histórico ativava `errexit` antes de carregar `dracut-lib.sh`. O Dracut 112 reproduziu a saída prematura com `RD_DEBUG=no`, antes da leitura de `prata.verity`. Com `rd.debug`, o resultado pode mudar. A correção lê exatamente um hash e um label de edição de `/proc/cmdline`, sonda o dispositivo diretamente com `blkid -p` e só entrega o mapper verificado ao `dmsquash-live`.

No Ventoy, reconhecer o dispositivo USB físico não confirma que o Linux descobriu a ISO emulada. Registre a versão e o modo do Ventoy. O caminho esperado no modo Normal é um dispositivo que `blkid` reconheça como `TYPE=iso9660` e `LABEL=PRATA_LIVE`, com o symlink `/dev/disk/by-label/PRATA_LIVE`. Se houver mapper Ventoy, confira o tipo e o label dele. O volume que contém o arquivo da ISO não substitui a própria ISO. Se a descoberta falhar, compare com VMware óptico ou QEMU/OVMF AHCI usando a mesma imagem, antes de mudar o encaminhamento no initqueue. O modo GRUB2 do Ventoy requer uma configuração GRUB2, ausente na mídia assinada desta receita. [Modos de boot do Ventoy](https://ventoy.net/en/doc_grub2boot.html)

### Reempacotamento do candidato histórico

Em uma janela autorizada, use o checkout limpo da correção, a candidata original e o `PRIVATE_ENV` restaurado. Execute como root com `BUILD_ROOT` definido:

```bash
bash build/repack-live-verity.sh fc47a513f623.RIUBwCTb "$private_env"
```

O script verifica a assinatura GPG e os hashes das duas ISOs originais, verifica as UKIs e confirma que ambas embutem o wrapper histórico. Ao lado do initramfs original, escreve um CPIO contendo somente o wrapper corrigido. A nova UKI mantém o kernel, a linha de comando assinada, Secure Boot, lockdown e a imposição de assinaturas. As duas novas ISOs reaproveitam o SquashFS e a árvore dm-verity originais. O script relê cada ISO, confere a entrada UEFI El Torito, valida de novo a UKI e o dm-verity e assina o manifesto. Só então disponibiliza o novo diretório indicado em `REPACK_OK`. A candidata original, seu RUN, a saída Stage4 e o K3 permanecem separados da nova saída.

Repita as provas de boot no VMware, no QEMU/OVMF e no Ventoy antes de aprovar as mídias corrigidas. A confirmação de Secure Boot exige `SecureBoot=1` e `SetupMode=0` no guest. O teste de boot deve verificar também o mapper `prata-verified` e a identidade do SquashFS, além do boot e da instalação pelo Calamares.

`make test-secure-boot OUT=/tmp/diretorio-novo` requer `OVMF_CODE` Secure Boot/SMM e `OVMF_VARS` autenticado vazio, ambos raw. O teste escreve apenas nas cópias descartáveis. Em QEMU 10.2.3 com OVMF do host, o controle sem PK e o aplicativo EFI assinado pela db executaram. Fora de Setup Mode, arquivos sem assinatura, de chave desconhecida, revogados na dbx e alterados foram recusados com Access Denied. O teste de artefatos verificou um hash dm-verity e rejeitou alteração de dados. Também verificou CMS em módulo comprimido e rejeitou alteração e chave diferente.

O aplicativo EFI de teste executou também em ISO óptica e USB com a ESP híbrida. O Dracut do host montou um initramfs isolado, sem módulos de kernel, e a inspeção confirmou o wrapper e veritysetup. O teste de assinatura GPG aceitou o payload original e rejeitou sua adulteração. O teste de reuso aceitou uma entrada autenticada para a árvore correta e rejeitou a troca de árvore e um pacote adulterado.

Use a [matriz QEMU/KVM](qa-candidato.md) para testar Live e Recovery, OVMF com certificado confiável e revogado, UKI alterada, dm-verity, Calamares e primeiro boot Btrfs por rEFInd com K0 e K3. O launcher avulso `tests/personal/boot-vm.sh` permanece para ensaios manuais, incluindo USB. O launcher aceita um socket swtpm por `SWTPM_SOCKET`. Inclua controles de rejeição de rEFInd e UKI sem assinatura, chave incorreta, UKI revogada e SquashFS alterado. Teste `modprobe` de módulo válido, desconhecido, adulterado e sem assinatura no guest. Verifique lockdown, Secure Boot e os logs dos módulos NVIDIA e do TPM. Cubra atualização com chaves disponíveis e ausentes, além de rollback.

A confirmação física exige os dois caminhos Windows, PCR e BitLocker após boot frio, preservação de PK/KEK/db/dbx, K0 e K3 na workstation, e driver NVIDIA sob carga. A promoção exige evidência vinculada ao SHA do candidato. O operador confirmou as ISOs, seus checks estáticos e K3 com módulos assinados no RUN histórico. O instalador em VM, os boots K0/K3, Windows/TPM/BitLocker e carga NVIDIA real ainda exigem as evidências correspondentes.

Referências [Microsoft, gerenciamento das chaves UEFI](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/windows-secure-boot-key-creation-and-management-guidance?view=windows-11), [atualização de certificados no Windows](https://learn.microsoft.com/en-us/troubleshoot/windows-client/windows-security/update-secure-boot-certificates), [systemd-stub](https://www.freedesktop.org/software/systemd/man/latest/systemd-stub.html) e [descoberta de partições GPT](https://www.freedesktop.org/software/systemd/man/latest/systemd-gpt-auto-generator.html).
