# PrataOS 1.0 — boot gráfico de fábrica

Decisões de 07/12 e 09/12/2026. Identidade visual integrada no código-fonte. A homologação do boot e da transição ao login depende das novas mídias.

## Especificação

- ISO Core/Full, Live gráfico e sistema instalado usam fundo preto, anel metálico centralizado e barra fina. O PNG transparente vem de `prataOS-logo-botão.png` da pasta PrataOS Art. As margens transparentes foram recortadas e o logo foi reduzido para 512 × 509.
- O tema `prata` mantém as funções de progresso estimado, mensagens e perguntas interativas. A inspeção do ZIP `prataOS-plymouth.zip` confirmou o uso do plugin `script` e identificou falhas nas referências a sprites e na inicialização do modo de suspensão. O tema de fábrica usa o script próprio.
- As entradas normais de GRUB e systemd-boot usam `quiet splash loglevel=3 systemd.show_status=error rd.systemd.show_status=error vt.global_cursor_default=0`. Um boot lento continua sem mensagens rotineiras. Falhas e prompts críticos continuam visíveis. O journal registra a inicialização. O firmware UEFI controla sua própria tela antes do Plymouth.
- Modo de diagnóstico: Esc durante Plymouth ou entrada textual no menu. Na ISO, Esc durante o timeout do GRUB; no sistema instalado, manter Espaço pressionado no início para revelar systemd-boot. K0 Recovery permanece textual. A entrada de diagnóstico não utiliza `quiet`/`splash` e desativa o Plymouth. A console serial da ISO continua disponível na entrada de diagnóstico.
- O login usa Breeze com Xenon 2 no [desktop e no SDDM](plasma-desktop-prataos-v1.0.md). Validar a transição na VM e no hardware.

## Integração

1. Na Gentoo Builder, preparar o Plymouth com `bash build/prepare-boot-splash.sh` (confirmação explícita do Portage; usa o snapshot travado do Gentoo; sem forçar pacote mascarado). A configuração do tema na Builder é usada pelo dracut, não modifica o sistema Core já instalado.
2. Usar diretórios de revisão novos em `PRATA_KERNEL_WORK` e `PRATA_NVIDIA_WORK`. Copiar o K0 oficial já verificado para `$PRATA_KERNEL_WORK/releases/k0.tar.zst` e gerar K1/K2 com `build/build-kernel.sh`. Criar o manifesto `PRATA_KERNEL_MANIFEST` com os SHA-256 de K0, K1 e K2, usando o mesmo formato e os mesmos nomes relativos do manifesto da fase 04. Com esse manifesto, gerar o initramfs NVIDIA e empacotar o bundle com os binpkgs da mesma versão do driver. Os scripts NVIDIA usam `PRATA_NVIDIA_WORK` para o initramfs, binpkgs e bundle. Criar `PRATA_NVIDIA_MANIFEST` com o SHA-256 do bundle final no formato do manifesto da fase 05.
3. Usar um `PRATA_MEDIA_WORK` novo para cada perfil Core/Full. Gerar o Stage 4 com `build/build-stage4.sh` e a mídia com `build/build-media.sh`, preservando as mídias anteriores. O pipeline verifica os SHA-256 dos PNGs no Stage 4 e compara o conteúdo do tema nos initramfs K0/K1/K2 com os arquivos preparados na Builder. O Recovery mantém menu visível e boot textual. `build/build-qa-live.sh` aplica a identidade ao root e ao initramfs do Live gráfico de QA, que usa seu payload histórico fixado.
4. `build/install-kernel.sh` escreve entradas systemd-boot normais e de diagnóstico. `installer/install-core.sh` oculta o menu no primeiro boot instalado. O tema e o runtime já estão dentro do Stage4 e initramfs, sem instalação/configuração após o primeiro login.
5. Para a próxima ISO gráfica integrada do Installer, usar o novo root Live e o novo initramfs K0, copiar o `install-kernel.sh` atualizado e os scripts/binaries atuais do Installer. Não reempacotar a E6 copiando seu initramfs antigo. Gerar e assinar a nova referência do payload conforme o processo de release, sem substituir a assinatura ou os hashes da Core homologada. Os scripts históricos de reempacotamento E5/E6 não são o pipeline de release v1.0.

## Critérios de aceitação

- ISO Core/Full inicia com anel e barra antes do ambiente Live. Verificar boot offline e instalação completa.
- Primeiro boot instalado K1 e K2 exibe o anel e transita ao SDDM. Testar login e desktop, incluindo a RTX 5060 Ti e o monitor Full HD a 144 Hz no K2.
- Verificar Esc durante o splash, entradas textuais, Recovery, mensagens críticas, prompts e consulta ao journal. Testar resolução baixa e alta, desligamento, reinício e inicialização rápida e lenta.
- Testes estáticos não substituem o boot real. Validar em VMware e hardware antes de publicar a versão 1.0. Preservar a VM e a ISO 02.8-E6 homologadas.
