# Evidências de aprovação do Calamares

Use [QEMU/KVM](qa-instalador-nativo.md) com OVMF Secure Boot, TPM 2.0, discos virtuais e NVRAM descartável. Prepare Windows com mídia Microsoft e use clones dos discos e do TPM por cenário. Registre commit, hashes das ISOs, versões de QEMU/OVMF, resultado e evidências no relatório assinado.

| Cenário | Evidência exigida |
| --- | --- |
| Live e Recovery | Boot direto, `SecureBoot=1`, `SetupMode=0`, dm-verity, lockdown, assinatura obrigatória e log TPM/PCR |
| Interface | Captura por tela, incluindo resumo, resultado e teclado na sessão GNOME Wayland. Verificar `us+intl`, ABNT2, idioma, fuso e persistência após login |
| Disco vazio, área livre e manual | GPT antes/depois, ESP PrataOS, Btrfs, subvolumes, tamanho escolhido e hashes das partições preservadas |
| Substituição e redimensionamento | Substituir Linux em imagem descartável. Redimensionar ext4 e Btrfs separadamente, verificar conteúdo e recusar redimensionamento Microsoft |
| Windows em disco compartilhado e separado | Usar Windows 11 real. Comparar ESP, MSR, Recovery e dados logo após instalar e antes do próximo boot Windows. Conferir a entrada UEFI original |
| Boot frio e repetição | Remover a ISO e usar a NVRAM da instalação. Confirmar rEFInd automático em dois boots frios, Windows por padrão quando detectado, K3/K0 e boot Windows direto. Verificar ausência de duplicatas para a mesma ESP |
| Cancelamento e falhas | Comprovar disco idêntico antes da confirmação. Após a primeira escrita, provocar falha em VM e verificar erro visível, limpeza e indicação do estado parcial. Testar falha UEFI e restauração da ordem |
| Rejeições criptográficas | Comprovar rejeição explícita de UKIs sem assinatura, alteradas ou revogadas, módulos adulterados ou sem assinatura, payload inválido e mídia corrompida |
| Ventoy | Comparar boot direto e Normal sob política estrita, incluindo rejeição de UKI adulterada. Registrar versão e limitações |
| Hardware | Registrar firmware, BitLocker e carregamento e estabilidade dos módulos NVIDIA na RTX sob autorização própria |

A fixture `install-dual` comprova preservação da partição sintética. Os dois ensaios Windows exigem um Windows 11 instalado. A promoção exige os cenários individuais e uma reconstrução limpa equivalente. [Critérios de promoção](qa.md)

## VMware Workstation

Crie uma VM descartável com UEFI, Secure Boot ativo e NVRAM nova para cada cenário. Converta somente o certificado público da candidata para DER com `openssl x509 -in secure-boot-db.pem -outform DER -out prata-efi.cer`. Coloque o DER ao lado do `.vmx` antes da primeira inicialização:

```ini
firmware = "efi"
uefi.secureBoot.enabled = "TRUE"
uefi.secureBoot.dbDefault.file0 = "prata-efi.cer"
uefi.secureBoot.dbDefault.append = "TRUE"
```

O ensaio de preparação no Workstation 26.0.1 verificou na NVRAM que a `db` continha os seis certificados padrão mais o certificado autorizado para a candidata. Durante a homologação, confirme `SecureBoot=1` e `SetupMode=0` dentro da Live, da Recovery e do ambiente instalado. Monte ISOs e discos virtuais descartáveis em cada cenário. [Configuração da base de confiança virtual](https://community.broadcom.com/vmware-cloud-foundation/discussion/how-to-replace-default-certificate-for-secure-boot-virtual-machine)

Ao iniciar a Live no VMware, use o menu de boot da VM para escolher a mídia uma vez. Retire qualquer configuração do hipervisor que imponha `bios.bootOrder` antes da instalação, para que o ensaio possa avaliar a ordem gravada pelo Calamares. Na primeira partida sem a ISO, registre o menu do rEFInd, `BootCurrent` e `BootOrder`. A entrada `PrataOS (rEFInd)` precisa ocupar a primeira posição. Um boot pelo caminho UEFI de fallback também pode mostrar o menu.

## Verificação do disco Windows virtual

Use uma sobreposição descartável com a imagem da instalação Windows de referência como base direta. Antes da instalação, verifique a sobreposição vazia com `pristine`. Desligue a VM após instalar o PrataOS e confira com `shared` para um disco compartilhado ou `pristine` para discos separados. Faça essa comparação antes de iniciar o Windows na sobreposição.

```bash
python3 tests/personal/qa-windows-overlay.py qemu-img "$WINDOWS_BASE" "$WINDOWS_OVERLAY" pristine
python3 tests/personal/qa-windows-overlay.py qemu-img "$WINDOWS_BASE" "$WINDOWS_OVERLAY" shared
```

O verificador exige imagens virtuais regulares, GPTs primária e de backup correspondentes e as quatro partições do Windows. Ele compara as entradas GPT e os bytes das partições Windows nos intervalos gravados na sobreposição. Os demais intervalos são lidos da própria base autenticada. No cenário compartilhado também exige a ESP FAT32 e a raiz Btrfs adicionadas. Registre o SHA-256 da base uma vez e proteja-a contra escrita durante todos os casos.
