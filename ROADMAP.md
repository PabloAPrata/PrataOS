# Roadmap do PrataOS

A Live reempacotada instalou o PrataOS em disco virtual vazio no QEMU/OVMF e no VMware. Nos dois casos, o sistema chegou ao GNOME após a remoção da mídia. [Resumo da homologação](docs/construir-live.md#homologação)

1. **Validar a construção do zero.** Gerar as ISOs Live e Recovery a partir de fontes públicas e conferir as versões, as flags e a configuração do K3 contra a referência. [Guia de construção](docs/construir-live.md) · [Inventário da referência](manifests/live-uefi-20261213/)
2. **Homologar as novas ISOs em VM.** Testar a inicialização da Live e da Recovery pelo rEFInd no VMware e no QEMU/OVMF. Instalar pelo Calamares em disco vazio e confirmar o primeiro boot pelo K0 até o GNOME.
3. **Homologar em hardware físico.** Depois dos testes em VM e com autorização para o disco de destino, instalar pelo Calamares, confirmar a inicialização pelo rEFInd e testar K3 e NVIDIA na máquina de referência.
