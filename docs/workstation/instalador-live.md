# Instalador da Live assinada

**Instalar PrataOS** abre o Calamares. As etapas nativas cobrem idioma, localização, teclado, armazenamento, usuário, resumo, progresso e reinicialização. O pacote `3.4.2-r2::prata-desktop` preserva os patches Gentoo e acrescenta a política PrataOS ao módulo `partition`. O Polkit permite iniciar o launcher fixo na sessão local e ativa. A conta `live` tem senha bloqueada e fica fora dos grupos administrativos.

## Armazenamento

Escolha disco vazio, espaço livre ou substituição pelo modo assistido, ou ajuste as partições no modo manual. O modo assistido em área livre permite escolher o tamanho da raiz. No modo manual, crie uma ESP FAT32 dedicada de pelo menos 1 GiB em `/boot/efi` e uma raiz Btrfs de pelo menos 28 GiB em `/`, no mesmo disco GPT. A receita cria os subvolumes Btrfs. Para Windows no mesmo disco, use espaço já liberado pelo Windows.

O resumo mostra as alterações que o KPMcore vai aplicar. Antes de gravar, o instalador autentica o payload e revalida a mídia, o disco, a GPT e as operações. A política protege ESPs anteriores, partições Microsoft e volumes ativos. Redimensionamento fica limitado a ext4 e Btrfs desmontados, condicionado à homologação. O cancelamento interativo está disponível antes da confirmação da gravação. Após uma falha durante a escrita, examine o estado com Recovery antes de repetir.

O módulo nativo aplica a seleção de teclado à sessão GNOME Wayland. A mesma seleção configura o sistema instalado e o padrão GNOME do primeiro login.

## Boot assinado

O instalador verifica e grava rEFInd, K3 e K0 na ESP de destino. O job final registra o rEFInd como primeira entrada UEFI e confirma por releitura. A ESP Microsoft é lida em modo somente leitura. O rEFInd usa Windows como padrão quando detectado e K3 nos demais casos, com K0 como opção de recuperação. Caso haja várias ESPs Windows, a detecção consulta a ordem UEFI. A validação interrompe o fluxo se a identificação continuar ambígua.

O firmware precisa confiar no certificado PrataOS original. O instalador preserva as bases de certificados. Verifique o boot direto do Windows e a política BitLocker separadamente. [Cadeia de confiança](secure-boot.md)

## Histórico e homologação

A receita anterior executava Zenity antes de abrir o Calamares. Falhas nessa fase podiam encerrar o launcher com diagnóstico no terminal. A causa do incidente original ainda precisa ser reproduzida na candidata histórica.

As ISOs assinadas usam dm-verity. No Ventoy, teste o modo Normal com `VTOY_SECURE_BOOT_POLICY=1` em OVMF e exija a rejeição explícita de uma UKI adulterada. O modo GRUB2 é incompatível com a política estrita. [Política do Ventoy](https://github.com/ventoy/Ventoy/blob/master/SecureBoot.md)

Siga [recuperação e reuso](recuperar-ambiente.md), [QA nativo](qa-instalador-nativo.md) e [matriz de evidências](qa-calamares.md).
