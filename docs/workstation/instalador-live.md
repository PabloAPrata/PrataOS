# Instalador da Live assinada

O RUN `fc47a513f623.RIUBwCTb` e o reempacotamento anterior permanecem como referência. O operador confirmou boot direto pelo pendrive com Secure Boot, lockdown em `integrity`, assinaturas obrigatórias de módulos, `prata-verified`, Measured UKI/OS e GNOME sem serviços com falha. Ventoy Normal e GRUB2 falharam nessa mídia. A receita abaixo ainda precisa ser exercitada em uma nova candidata.

## Fluxo e política de armazenamento

**Instalar PrataOS** abre a preparação gráfica que acompanha o Calamares. Escolha o disco pelo modelo, capacidade e caminho estável. Em GPT, selecione uma ESP dedicada e uma raiz vazias, ou uma região livre na qual criar ambas com tamanho de raiz selecionável. Um disco sem tabela, partições ou assinaturas pode receber uma nova GPT. A ESP própria de 1 GiB evita reutilizar a ESP Microsoft. A raiz precisa de pelo menos 28 GiB. As outras partições são preservadas sem montagem, redimensionamento ou exclusão. Prepare previamente o espaço livre pelos meios apropriados ao sistema existente e siga o roteiro de backup do dual boot. Discos ativos, híbridos e com partições montadas, swap ou mapeamentos ativos são recusados quando aplicável à operação.

A preparação aplica o teclado à sessão GNOME Wayland do usuário `live` via GSettings. Selecione `br` para ABNT2 ou `us+intl` para o leiaute internacional. O resumo da preparação identifica o disco, descreve GPT/setores, formatações FAT32 e Btrfs, montagens, extração, boot e partições preservadas. Digite o ID do disco para aceitar o plano. A confirmação final que dispara a gravação ocorre na etapa **Resumo** do Calamares. Para mudar o destino ou o teclado, feche o Calamares e abra novamente **Instalar PrataOS**.

O wrapper grava o plano em `/run`, em um diretório root:0700, com arquivo 0600. O job `prata-storage` revalida UEFI, Secure Boot, o payload assinado, identidade do disco, opções selecionadas, assinaturas de filesystems e GPT. A inclusão em espaço livre verifica os limites e compara a GPT resultante antes de formatar. Uma falha após a gravação da GPT pode deixar novas partições vazias. Examine o estado no Recovery antes de repetir. Nenhum job pede dados pelo console na fase de execução.

O job `prata-keyboard` grava XKB no destino, usando a mesma seleção. `prata-configure-gnome-keyboard` compila o padrão de GSettings para novas contas e `prata-configure-boot` instala os carregadores a partir do payload. Os dois scripts são conferidos pelo validador da imagem. A sequência continua offline. A NVRAM e a ESP do Windows ficam sob controle do operador.

O Polkit aceita somente a ação personalizada e o caminho exato do wrapper para o usuário local, ativo, com destino root. `live` continua com senha bloqueada e fora de grupos administrativos. `pkexec` genérico é negado para essa conta. A autorização gráfica aplica-se ao instalador na própria sessão Live. A sessão gráfica e as credenciais da instalação continuam exigindo supervisão do operador.

## Ventoy

O modo Normal emula mídia óptica durante UEFI. Para o Linux localizar o arquivo após a transição, a ISO se identifica com `ventoy.dat` e o initramfs lê `VentoyOsParam` do efivarfs. O hook valida o formato e o checksum, encontra a partição pelo GUID Ventoy no setor inicial do dispositivo USB e abre a ISO com um loop somente leitura a partir de uma montagem restrita. A ISO precisa ter filesystem e rótulo esperados. O wrapper dm-verity ainda autentica o SquashFS com o hash da UKI. O checksum Ventoy serve à descoberta. A autenticidade vem do boot UEFI e do dm-verity. [Formato e descoberta](https://www.ventoy.net/en/doc_compatible_format.html)

Para a homologação do Normal, exija a política estrita de Secure Boot do Ventoy, `VTOY_SECURE_BOOT_POLICY=1`, e um bootloader previamente confiável no ambiente de ensaio. Verifique uma UKI assinada e a rejeição da sua cópia adulterada. Nenhum passo instala chaves no computador físico. O caminho foi projetado para USB. Priorize um pendrive exFAT na primeira rodada e exercite separadamente os outros filesystems disponíveis no K0. [Política do Ventoy](https://github.com/ventoy/Ventoy/blob/master/SecureBoot.md)

O modo GRUB2 procura uma configuração antes de iniciar o kernel. A mídia assinada usa a UKI na ESP El Torito e não fornece configuração GRUB2. A mensagem observada é emitida nessa procura. O modo segue sem suporte em mídia assinada até que uma cadeia que valide a UKI e entregue a localização da ISO seja comprovada. Use boot direto ou homologue o modo Normal. [Busca no GRUB2 do Ventoy](https://github.com/ventoy/Ventoy/blob/master/INSTALL/grub/grub.cfg)

## Candidata derivada e homologação

Use o [procedimento nativo de homologação](qa-instalador-nativo.md) para restaurar temporariamente as chaves originais, reempacotar e preparar os ensaios. A partir do checkout limpo desta revisão, execute no terminal nativo como root **após autorização**, com as ferramentas EFI autenticadas no PATH e o ambiente privado original restaurado em tmpfs:

```bash
export BUILD_ROOT=/mnt/prata-build
bash build/repack-live-installer.sh fc47a513f623.RIUBwCTb /run/prata-signing.XXXXXXXX/build.env
```

Execute no tmux. O script registra caminho e progresso em `repack.log`, autentica a candidata-base, confere dm-verity, mantém o K0 byte a byte, reutiliza o payload Target sem alterações e gera SquashFS, árvores dm-verity, initramfs, UKIs, ESPs das ISOs e hashes em um diretório novo. Use o caminho indicado por `REPACK_INSTALADOR=OK CANDIDATE=...` como terceiro argumento de `candidate-vm-qa.sh prepare`, após RUN e TOOLS_ROOT. Nenhuma etapa recompila Portage, kernels ou NVIDIA. A estimativa inicial é de 15 a 30 minutos de reempacotamento e 45 a 90 minutos de QA virtual, com variação de I/O e interação gráfica.

Na [matriz da candidata](qa-candidato.md), cubra instalação em disco vazio e em GPT com ESP e dados sintéticos, cancelamento antes da confirmação, seleção da mídia de origem rejeitada, boot rEFInd/K3/K0 e persistência do teclado. No GNOME Live e no primeiro login após instalar, rode:

```bash
gsettings get org.gnome.desktop.input-sources sources
hostnamectl --static
```

Compare com a seleção do instalador e com `prataos-live` na Live. Confira uma tecla distintiva do layout. Verifique que há um único atalho e que `pkexec /usr/bin/id` foi negado na Live. Evidências do disco virtual demonstram preservação da GPT e dos bytes do fixture. Windows 11, TPM 2.0, BitLocker, firmware da workstation e Ventoy no pendrive físico têm homologação própria.
