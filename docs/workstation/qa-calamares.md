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
