# Instalador da Live UEFI

**Instalar PrataOS** abre o Calamares. As etapas nativas cobrem idioma, localização, teclado, armazenamento, usuário, resumo, progresso e reinicialização. O pacote `3.4.2-r2::prata-desktop` preserva os patches Gentoo e acrescenta a política PrataOS ao módulo `partition`. O Polkit permite iniciar o launcher fixo na sessão local e ativa. A conta `live` tem senha bloqueada e fica fora dos grupos administrativos.

## Armazenamento

Escolha disco vazio, espaço livre ou substituição pelo modo assistido, ou ajuste as partições no modo manual. O modo assistido em área livre permite escolher o tamanho da raiz. No modo manual, crie uma ESP FAT32 dedicada de pelo menos 1 GiB em `/boot/efi` e uma raiz Btrfs de pelo menos 28 GiB em `/`, no mesmo disco GPT. A receita cria os subvolumes Btrfs. Para Windows no mesmo disco, use espaço já liberado pelo Windows.

O resumo mostra as alterações que o KPMcore vai aplicar. Antes de gravar, o instalador autentica o payload e revalida a mídia, o disco, a GPT e as operações. A política protege ESPs anteriores, partições Microsoft e volumes ativos. Redimensionamento fica limitado a ext4 e Btrfs desmontados, condicionado à homologação. O cancelamento interativo está disponível antes da confirmação da gravação. Após uma falha durante a escrita, examine o estado com Recovery antes de repetir.

O módulo nativo aplica a seleção de teclado à sessão GNOME Wayland. A mesma seleção configura o sistema instalado e o padrão GNOME do primeiro login.

## Inicialização instalada

O instalador verifica e copia os binários de boot, K3 e K0 para a ESP dedicada. O firmware usa o caminho padrão UEFI `EFI/BOOT/BOOTX64.EFI`, com K0 selecionado no primeiro boot e K3 disponível no menu. A validação final confere os arquivos copiados na ESP do PrataOS.

Quando a Live é gravada setor a setor, o pendrive pode mostrar sua própria partição EFI. O destino da instalação é o disco escolhido no Calamares, com uma ESP dedicada ao PrataOS.

A candidata atual inicia em UEFI com Secure Boot desativado. O instalador verifica o Target com GnuPG e a integridade da Live com dm-verity.

## Histórico e homologação

A receita anterior executava Zenity antes de abrir o Calamares. Falhas nessa fase podiam encerrar o launcher com diagnóstico no terminal. A causa do incidente original ainda precisa ser reproduzida na candidata histórica.

Consulte o [procedimento de reuso](recuperar-ambiente.md) e a [matriz de instalação](qa-calamares.md).
