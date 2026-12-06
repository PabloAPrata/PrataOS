# Fase 00 — inventário inicial

Data da coleta: 03/12/2026. Consultas locais somente de leitura; não representam benchmarks nem diagnóstico completo de estabilidade.

## Sistema e hardware

- Windows 11 Pro, 64 bits, build 26300.
- CPU: AMD Ryzen 7 5700X, 8 núcleos e 16 processadores lógicos. Virtualização no firmware informada como habilitada. A propriedade Windows `SecondLevelAddressTranslationExtensions` retornou `False`; confirmar por outro método antes de tirar conclusões sobre SLAT.
- Placa-mãe: MSI B550M PRO-VDH WIFI (MS-7C95), versão 1.0. BIOS AMI 2.P2, data reportada 24/08/2026.
- Memória: 32 GiB em quatro módulos Kingston de 8 GiB; velocidade configurada reportada de 3200 MT/s. Dois modelos de módulo presentes; latência, canais e FCLK ainda não verificados.
- GPU: NVIDIA GeForce RTX 5060 Ti, 16311 MiB informados pelo driver; driver NVIDIA 621.47, CUDA UMD 13.5 informada pelo nvidia-smi. Isso não comprova que o toolkit CUDA esteja instalado.
- Discos físicos: Kingston SNV2S500G, 500 GB; Fanxiang S660 2 TB; ambos NVMe e com estado `Healthy` reportado pelo Windows. Esse estado não substitui análise SMART detalhada.
- Volumes: C: aproximadamente 262 GiB livres; D: aproximadamente 1.234 GiB livres. A relação entre cada volume e disco físico ainda precisa ser confirmada. A reserva planejada para o projeto é de 550 GB.

## Ambiente de desenvolvimento

- Ubuntu 26.04.1 LTS no WSL2, em execução; kernel 6.18.58.1-microsoft-standard-WSL2.
- `nvidia-smi` no Ubuntu identifica a RTX 5060 Ti e o driver 621.47. Teste de carga CUDA real pendente.
- Git disponível no Windows. O diretório do projeto ainda não é um repositório Git.
- VMware e ferramentas de benchmark não foram encontrados no PATH; isso não confirma sua ausência do computador.

## Pendências para aprovação da Fase 00

- Confirmar backup independente e verificar a recuperação de arquivos importantes.
- Inventário detalhado e sensores com HWiNFO; RAM e FCLK com ZenTimings; PCIe, Resizable BAR e integridade SMART do SSD.
- Registrar benchmarks de CPU, GPU e jogos, SSD, IA e renderização, incluindo condições de teste, versões, temperaturas e métricas previstas no AGENTS.md.
- Confirmar estabilidade do hardware sob carga. Dados e resultados ainda não coletados não devem ser considerados aprovados.
- Investigar a propriedade SLAT reportada e confirmar a associação dos volumes aos discos.

## Decisão e continuação — 03/12/2026

Por decisão do responsável pelo projeto, benchmarks, testes de estabilidade e confirmação de backup verificável foram pulados. Não foram executados nem aprovados. A Fase 00 segue com critérios originais não atendidos; o trabalho no laboratório prossegue por decisão explícita.

- Associação confirmada: D: está no Fanxiang S660 de 2 TB (disco 0); C: no Kingston de 500 GB (disco 1).
- O Windows informa um hipervisor em execução; por isso os campos de requisitos Hyper-V em `Get-ComputerInfo` vieram vazios. O WSL2 está funcional. A propriedade SLAT anterior permanece inconclusiva para dimensionar uma VM VMware.
- O Ubuntu no WSL expõe AVX2, FMA, BMI1 e BMI2. Isso não comprova a exposição dessas instruções à futura VM Builder; verificar dentro dela.
- Nenhuma instalação VMware foi identificada nas entradas comuns de aplicativos instalados ou no PATH. O download oficial requer acesso ao portal Broadcom; a instalação e as VMs ainda não foram realizadas.
- O inventário detalhado de sensores, FCLK, PCIe, Resizable BAR e SMART permanece pendente.

## Relatório HWiNFO e laboratório — 03/12/2026

Fonte: relatório HWiNFO 8.60 gerado às 10:36. Dados são uma fotografia da coleta.

- GPU: BAR redimensionável atualmente em 16 GB; monitor LG UltraGear informa intervalo de 60–144 Hz. A taxa efetivamente selecionada não foi confirmada.
- Fanxiang S660: PCIe 4.0 x4 a 16 GT/s, temperatura reportada 43 °C, 100% de reserva disponível e zero erros de mídia. O contador registra 63 minutos acima do limite de aviso e zero acima do crítico; investigar refrigeração e acompanhar esse contador. Não é prova de falha atual.
- Kingston: link reportado x4 a 8 GT/s; temperatura de 47 °C e 100% de reserva disponível. Valores de link podem variar com a topologia ou gestão de energia.
- VMware Workstation 26.0.1 instalado. VM Builder preparada em `artifacts/vms/gentoo-builder`: UEFI, 12 vCPUs, 22 GiB de RAM e disco virtual expansível de 300 GB. Nenhuma ISO foi conectada e nenhum sistema foi instalado.
- Tentativa inicial de ligar a VM falhou: processo VMware apresentou exceção 0xc0000005; consultar `vmware.log`. A causa ainda não está determinada e a VM não foi validada.

## Correção da inicialização da Builder

O log apontou ausência de slot PCIe para o adaptador e1000e na configuração inicial. A troca pelo adaptador virtual e1000 permitiu iniciar a VM; `vmrun list` confirmou a execução. A VM foi desligada após a verificação, pois ainda não há mídia inicializável. A inicialização de um sistema convidado, a rede e os recursos da CPU continuam sem validação.

## Mídia oficial e boot Live — 03/12/2026

- ISO minimal AMD64 de 29/11/2026 obtida de distfiles.gentoo.org; assinatura OpenPGP válida com chave primária `13EBBDBEDE7A12775DFDB1BABB572E0E2D182910` (fingerprint comparada à publicada pelo Gentoo). SHA-256: `b967877a9116cc11068ad83b056458b3f987c309e3191bc374d936f57249e531`.
- Bridges PCI adicionadas à VM para disponibilizar o controlador SATA; boot UEFI da mídia confirmado. O Live reconheceu o disco virtual de 300 GiB e 12 CPUs.
- A mídia Live usa OpenRC; o sistema Builder instalado será configurado separadamente conforme o plano systemd.
- Na inicialização, NetworkManager foi reportado inativo/offline; conectividade da VM precisa ser diagnosticada. Nenhum particionamento ou instalação foi iniciado.

## Laboratório virtual — 03/12/2026

- Builder instalada no disco virtual próprio de 300 GiB: Gentoo AMD64 multilib com perfil `default/linux/amd64/23.0/systemd`, kernel binário oficial `6.18.65-gentoo-dist-bin`, root Btrfs e ESP FAT32. Boot UEFI independente da mídia Live confirmado; systemd relatou `running` e não havia unidades com falha.
- Repositório Gentoo inicial obtido com `emerge-webrsync`; assinatura do snapshot verificada pela ferramenta. Stage 3 systemd de 29/11/2026 verificado com a chave de release antes da extração.
- Git 2.56.1 instalado; SSH por chave e DHCP via systemd-networkd funcionaram. Endereços DHCP podem mudar entre a mídia Live e o sistema instalado. A chave privada de acesso está em `artifacts/`, fora do versionamento; conta root sem senha conhecida e login SSH por senha desabilitado.
- Na Builder instalada, flags AVX2, FMA, BMI1 e BMI2 foram observadas. Isso não constitui validação exaustiva de todas as instruções Zen 3.
- Snapshot VMware `builder-base-2026-12-03` criado com a Builder desligada após o primeiro boot. Não substitui uma cópia de segurança independente da VM.
- VM Testing criada separadamente, UEFI, 8 vCPUs, 12 GiB RAM e disco expansível vazio de 100 GiB; inicialização da VM foi testada, ainda sem sistema ou ISO.
- A entrada systemd-boot atual foi criada manualmente para o kernel inicial. Antes de atualizar/remover o kernel, configurar e validar a integração `sys-kernel/installkernel[systemd-boot]`, incluindo atualizações da entrada; caso contrário o próximo kernel pode não aparecer no boot.
- Ajustes específicos do projeto, configuração de Portage/CPU, Catalyst, snapshots de sistema e pipeline ainda estão pendentes. A Fase 00 permanece com as verificações puladas registradas acima.
