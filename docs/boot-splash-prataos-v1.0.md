# PrataOS 1.0 — boot gráfico de fábrica

Decisão: 07/12/2026. Implementação no código-fonte; aprovação visual e funcional pendentes.

## Especificação

- ISO Core/Full e Live gráfico: fundo preto, símbolo branco original fornecido pelo projeto, centralizado, com barra fina abaixo. Sem texto rotineiro. O PNG transparente é derivado do SVG original sem modificar o desenho, removendo apenas as margens transparentes.
- Progresso baseado no callback do Plymouth (estimativa do boot, não porcentagem medida dos serviços); sem temporizador artificial nem atraso extra. Mensagens importantes e perguntas continuam visíveis. A tela de firmware UEFI precede o Plymouth e não é controlada pelo tema.
- K1 (VMware) e K2 (NVIDIA): `quiet splash loglevel=3 systemd.show_status=auto rd.systemd.show_status=auto vt.global_cursor_default=0`. Não desabilitar o journal. A saída gráfica depende de DRM/KMS; manter o fallback de texto.
- Modo de diagnóstico: Esc durante Plymouth ou entrada textual no menu. Na ISO, Esc durante o timeout do GRUB; no sistema instalado, manter Espaço pressionado no início para revelar systemd-boot. K0 Recovery permanece textual. A entrada de diagnóstico não utiliza `quiet`/`splash` e desativa o Plymouth. A console serial da ISO continua disponível na entrada de diagnóstico.
- Sem mudança no SDDM, permissões do Engine, política Polkit, partições ou confiança do instalador. A integração do tema não implica homologação do handoff para o SDDM.

## Integração

1. Na Gentoo Builder, preparar o Plymouth com `bash build/prepare-boot-splash.sh` (confirmação explícita do Portage; usa o snapshot travado do Gentoo; sem forçar pacote mascarado). A configuração do tema na Builder é usada pelo dracut, não modifica o sistema Core já instalado.
2. Gerar novos Stage4 Core/Full com `build/build-stage4.sh`, novos artefatos K1/K2 com `build/build-kernel.sh`, initramfs NVIDIA com `build/build-nvidia-k2-initramfs.sh` e bundle K2 com `build/package-nvidia-k2.sh`. K0 continua sendo o kernel da distribuição. Preservar os artefatos homologados e usar diretórios de release novos; atualizar os manifestos de hash com os novos artefatos antes de seus consumidores.
3. `build/build-media.sh` integra Plymouth no root Live e no initramfs K0, usa menu GRUB oculto no boot normal e valida o Stage4 e initramfs K1/K2 antes de publicar. O Recovery mantém menu visível e boot textual. `build/build-qa-live.sh` também gera splash K0 no Live gráfico, mas permanece um pipeline QA com payload histórico fixado, não uma release nova.
4. `build/install-kernel.sh` escreve entradas systemd-boot normais e de diagnóstico. `installer/install-core.sh` oculta o menu no primeiro boot instalado. O tema e o runtime já estão dentro do Stage4 e initramfs, sem instalação/configuração após o primeiro login.
5. Para a próxima ISO gráfica integrada do Installer, usar o novo root Live e o novo initramfs K0, copiar o `install-kernel.sh` atualizado e os scripts/binaries atuais do Installer. Não reempacotar a E6 copiando seu initramfs antigo. Gerar e assinar a nova referência do payload conforme o processo de release, sem substituir a assinatura ou os hashes da Core homologada. Os scripts históricos de reempacotamento E5/E6 não são o pipeline de release v1.0.

## Critérios de aceitação

- ISO Core/Full inicia com logo e barra antes do ambiente Live, sem configuração manual; verificar boot offline e instalação completa.
- Primeiro boot instalado K1 e K2: logo e barra, transição SDDM, login e desktop funcional. Em K2 testar NVIDIA e o handoff DRM/KMS físico; não alterar os parâmetros NVIDIA homologados para simular uma aprovação.
- Esc revela diagnóstico; entradas textuais e Recovery continuam funcionais; falhas de boot e prompts críticos não ficam ocultos; journal permanece consultável. Testar resolução baixa e alta, desligamento/reinício e inicialização rápida/lenta.
- Testes estáticos não substituem o boot real. Validar em VMware e hardware antes de publicar a versão 1.0. Preservar a VM e a ISO 02.8-E6 homologadas.
