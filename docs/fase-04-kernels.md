# Fase 04 — K0 Recovery, K1 Virtual, K2 físico e planejamento K3

**Última atualização: 06/12/2026.** K0/K1 mantêm as validações históricas em VM; K2 permanece empacotado, com boot físico pendente. K3 é planejamento futuro (E06), não integrante das mídias atuais.

A Tarefa 2 usa a série estável 6.18 do snapshot Gentoo fixado em
`manifests/gentoo-repository.lock`. A revisão 6.18.65 tem a keyword estável
`amd64` nesse snapshot. Os módulos NVIDIA Open 595.112.07, também estáveis
no snapshot, são compilados contra o K2. K3 fica adiado até a homologação física D01–D04 e o baseline mensurável E01, conforme o ROADMAP.

| Variante | Kernel | Finalidade |
| --- | --- | --- |
| K0 Recovery | `6.18.65-gentoo-dist-bin` | Kernel genérico oficial, initramfs próprio com shell e ferramentas Btrfs, disco virtual e armazenamento físico |
| K1 Virtual | `6.18.65-gentoo-prata-k1` | Kconfig para VMware, incluindo LSI Logic, PVSCSI, e1000, e1000e, VMXNET3, VMCI e vmwgfx |
| K2 físico | `6.18.65-gentoo-prata-k2` | Configuração conservadora para o Ryzen 7 5700X e a B550M PRO-VDH WiFi, com NVMe, AMD P-State, USB xHCI, RTL8111/8168, Intel AC 3168 e áudio HDA |
| K3 personalizado (planejado) | Flavor `prata-k3` proposto; versão a definir conforme baseline | Kernel específico do hardware físico homologado, compilado localmente e validado contra K2; não construído |

K1 e K2 partem da configuração do kernel Gentoo binário fixado. Os
fragmentos em `config/kernel/` mantêm a configuração de CPU genérica da
distribuição e desativam sched_ext. O K2 incorpora microcódigo AMD ao
initramfs e leva os módulos NVIDIA Open e firmware GSP no pacote. A
instalação do espaço de usuário NVIDIA correspondente e a validação da
RTX ficam para as etapas de drivers e hardware físico.

## Construção na Builder

Procedimento histórico de K0/K1/K2. Não iniciar um novo build nem sobrescrever releases existentes sem autorização e preflight; K3 terá procedimento próprio após o gate E06.

O script usa o filesystem Linux interno da Builder. Obtenha os dois
pacotes fixados pelo Portage e os distfiles do firmware e do driver
pelo repositório já autenticado. A configuração-base e o binário K0 são
obtidos do pacote oficial `gentoo-kernel-bin`.

```bash
USE=-experimental emerge --noreplace --oneshot =sys-kernel/gentoo-sources-6.18.65
emerge --noreplace --oneshot =sys-kernel/gentoo-kernel-bin-6.18.65
repo=/var/db/repos/gentoo
ebuild "$repo/sys-kernel/linux-firmware/linux-firmware-20261019.ebuild" fetch
ebuild "$repo/x11-drivers/nvidia-drivers/nvidia-drivers-595.112.07-r2.ebuild" fetch

bash build/build-kernel.sh k0
bash build/build-kernel.sh k1
bash build/build-kernel.sh k2
```

Os pacotes saem em `/var/lib/gentoo-performance/kernel/releases/`. Cada um
contém kernel, módulos, configuração efetiva, initramfs, manifesto e
checksums. Os initramfs fornecem os drivers antes de acessar o rootfs e
recebem o UUID da instalação por meio da entrada UEFI.

## Instalação e teste na Testing

Transfira as cópias dos pacotes K0 e K1 para a Testing e execute como root,
a partir do checkout dos scripts. A Testing deve estar inicializada
via UEFI, com Btrfs em `/` e o ESP montado. Mantenha o boot padrão
existente durante a validação por seleção única.

```bash
bash build/install-kernel.sh /caminho/k0.tar.zst
bash build/install-kernel.sh /caminho/k1.tar.zst
bootctl set-oneshot prata-k1.conf
systemctl reboot
# Depois do boot do K1:
bash tests/boot/check-kernel.sh k1
bootctl set-oneshot prata-k0.conf
systemctl reboot
# Depois do boot do K0:
bash tests/boot/check-kernel.sh k0
```

O menu também oferece `prata-k0-console.conf`, que abre um shell no
initramfs antes da troca para o rootfs real. Nesse shell, o rootfs montado
fica acessível em `/sysroot`. A entrada K2, `prata-k2.conf`, é gerada
quando o pacote físico é instalado no destino.

## Aprovação da Tarefa 2 em 04/12/2026

- [x] **K1 Virtual.** Boot UEFI com a entrada `prata-k1.conf`, initramfs
  K1, systemd e rootfs Btrfs. Drivers `mptspi`, `e1000` e `vmwgfx`
  carregados na Testing.
- [x] **K0 Recovery.** Boot UEFI com a entrada `prata-k0.conf` e o
  initramfs genérico K0. Uma segunda montagem Btrfs do mesmo rootfs em
  modo somente leitura confirmou acesso ao sistema instalado. A
  validação usou a entrada de boot normal do K0.
- [x] **K2 físico.** Pacote verificado com kernel, módulos, initramfs e
  microcódigo AMD. Os cinco módulos NVIDIA Open 595.112.07 apresentaram
  o vermagic do K2 e as dependências de `nvidia_drm` foram resolvidas
  na árvore extraída do pacote. O ESP da Testing recebeu a entrada
  `prata-k2.conf`.
- [ ] **Boot do K2.** Pendente de validação no hardware físico.

As cópias locais dos pacotes ficam em `artifacts/kernels/`. Os hashes
conferidos na Builder, no Windows e na Testing constam em
`manifests/fase-04-kernels-sha256.txt`. O snapshot VMware
`pre-kernels-prata-2026-12-04` registra o estado anterior da Testing.
O K1 ficou como entrada padrão após um novo boot confirmado. A entrada
original `testing.conf` continua disponível no menu.

## Estado das variantes em 06/12/2026

A nova Core A04/A05 e a Full candidata C02 reutilizam os kernels e o conjunto NVIDIA já empacotados. A auditoria estática da Full confirmou os três flavors 6.18.65, initramfs e módulos correspondentes. A ISO gráfica de QA da tarefa 02.4-I reutiliza K0 `6.18.65-gentoo-dist-bin`; a entrada UEFI foi posteriormente exercitada no boot gráfico de QA, inclusive na v2; nenhuma alteração de kernel foi necessária para corrigir Polkit. Não incorporar K3 a essas mídias nem alterar os kernels publicados para preparar o experimento.

## Planejamento futuro — E06: K3 personalizado

**Estado: pendente / adiado.** Dependências: homologação física D01–D04, baseline de desempenho E01, inventário físico e autorização do operador. O K3 não é requisito da primeira Full, do Installer v0.2/v0.3 ou do Prata Setup v1.0. Não iniciar sua implementação na Builder VMware antes dessas dependências.

### Objetivo e escopo

Construir no computador físico um kernel específico do PrataOS para o hardware real, a partir da configuração K2 homologada. Reduzir drivers, módulos e subsistemas comprovadamente desnecessários, mantendo desempenho e funcionalidade. Minimizar uso de CPU e latência quando mensurável; menor tamanho do kernel ou menor número de módulos não garante maior FPS nem maior throughput. O objetivo não é minimizar RAM ou espaço em disco à custa do desempenho ou da confiabilidade.

| Componente alvo | Diretriz proposta, a confirmar em D01/D02 |
| --- | --- |
| AMD Ryzen 7 5700X (Zen 3), sem GPU integrada | Manter SMP, microcódigo AMD, ACPI, gerenciamento de energia/AMD P-State conforme suportado, sensores e mitigação de vulnerabilidades. Otimização de CPU específica somente após validação do toolchain e flags reais (E02). |
| MSI B550M PRO-VDH WiFi | Manter PCIe, controladores xHCI USB, SATA/AHCI quando necessário, rede cabeada/Wi-Fi/Bluetooth, áudio HDA, I2C/SMBus e sensores identificados. Os modelos de controladores citados no K2 são hipóteses de suporte até inventário físico. |
| NVIDIA RTX 5060 Ti 16 GB | Manter infraestrutura PCIe/DRM/KMS, firmware e NVIDIA Open compatível com a versão do kernel; preservar Wayland, XWayland, Vulkan, CUDA, vídeo e bibliotecas multilib do espaço de usuário. Avaliar a retirada do `amdgpu` e de outros drivers de GPU não utilizados, sem retirar infraestrutura gráfica comum, console ou fallback necessário. |
| Fanxiang S660 NVMe 2 TB | Manter NVMe/PCIe, GPT, ESP/FAT, Btrfs e requisitos de montagem/recuperação. Não excluir USB storage, UAS ou suporte de mídia externa exigido pelo fluxo de backup/recuperação. |
| Periféricos e monitor 1080p/144 Hz | Preservar USB, HID, input, controles Xbox e outros dispositivos realmente usados, áudio/vídeo e hotplug necessários; confirmar inventário e cargas autorizadas. |

A lista de hardware é o alvo conhecido, não uma detecção concluída. A presença/ausência de dispositivos, incluindo módulos opcionais da placa-mãe, deve ser confirmada por identificação PCI/USB e inventário real. O relatório do Windows/HWiNFO pode complementar o inventário, mas não substitui os drivers vinculados no Gentoo nem os testes de boot e uso real.

### Sequência de trabalho proposta (sem novos IDs normativos)

1. **Inventário físico e baseline K2:** registrar CPU flags, PCI/USB IDs, módulos carregados e associados a dispositivos, configuração K2, firmware, árvore de dependências, initramfs, serviços, periféricos, requisitos de armazenamento e workloads. Coletar dados após cold boot, uso de USB/rede/áudio, jogos, IA, render e recuperação, não apenas em repouso.
2. **Classificação de Kconfig:** partir do K2 efetivo, não de uma configuração vazia. Classificar cada opção a mudar como obrigatória, condicional ou candidata à remoção, com justificativa e dependências. Diferenciar driver de GPU AMD de microcódigo e gerenciamento de CPU AMD. Examinar também dispositivos não conectados, módulos carregados sob demanda e requisitos de recuperação. `localmodconfig`, se usado, é somente ponto de partida; revisar o diff e restaurar itens necessários que não estavam carregados.
3. **Construção local isolada:** definir versão e flavor próprios, fonte fixada, configuração final e toolchain. Reutilizar código de build existente quando aplicável. Verificar dependências de Kconfig, compilar K3 e módulos NVIDIA correspondentes; gerar initramfs e manifesto/checksums. Não alterar K0, K1, K2, o perfil genérico das ISOs nem substituir o diretório de módulos do K2. Não assumir que a opção de otimização `-march=znver3` de usuários se aplica diretamente ao Kbuild; usar opções suportadas e testar no hardware físico. Não aplicar flags globais experimentais na VM.
4. **Boot de teste e regressão funcional:** instalar o candidato em entrada própria (nome `prata-k3.conf` proposto) e árvore de módulos independente, com seleção única autorizada, preservando o default K2. Verificar que há espaço na ESP, snapshot/backup e entradas funcionais de K0/K2 antes de reiniciar. Validar o conjunto NVIDIA, inicialização, sessões, periféricos, energia e workloads. Se falhar, retornar ao K2 sem reconstruir o sistema; recuperar com K0 se necessário.
5. **Medição e promoção:** repetir o protocolo E01 com K2 e K3, isolando alterações. Registrar dados brutos, variação, custos, estabilidade e regressões. Só alterar o boot padrão ou promover um pacote após os critérios abaixo e autorização explícita. Nenhum ganho é presumido.

### Inventário proposto no K2 físico (somente leitura)

Após D01/D02 e com autorização, executar em ambiente físico homologado; a disponibilidade de ferramentas deve ser confirmada, sem instalar pacotes automaticamente:

```bash
uname -r
lscpu
lspci -nnk
lsusb
lsusb -t
lsmod
lsblk -o NAME,TYPE,TRAN,FSTYPE,SIZE,MOUNTPOINTS
findmnt /
findmnt /boot
```

Complementar com configuração efetiva do K2 (`/proc/config.gz`, se disponível, ou a configuração registrada no pacote), logs de boot e mapa de firmware/módulos. Registrar IDs de dispositivos e requisitos; omitir segredos e dados desnecessários. Para diagnóstico privilegiado, solicitar somente os acessos indispensáveis.

### Requisitos a preservar

- Boot UEFI/systemd-boot, initramfs Dracut, módulos e firmware correspondentes ao kernel, NVMe, ESP/FAT, Btrfs e recuperação dos subvolumes; manter caminhos de fallback K0/K2 independentes e K1 para VMware.
- systemd, cgroups v2, namespaces, seccomp, mecanismos de segurança e mitigação ativos conforme baseline. Não desabilitar proteção para obter ganhos sem decisão específica e avaliação de risco. Preservar requisitos dos módulos NVIDIA, headers e política de assinatura/Secure Boot definida em D01.
- Steam/Proton, Flatpak e compatibilidade necessária de 32 bits, sincronização e input, suporte a containers/IA local quando aprovado, aceleração NVIDIA, Vulkan, áudio PipeWire/WirePlumber e rede. Os componentes de espaço de usuário continuam sujeitos aos perfis de build correspondentes; K3 não os substitui.
- Não remover suporte apenas porque um módulo não aparece em `lsmod` no primeiro boot. Manter drivers integrados ao kernel, dispositivos usados no initramfs, hotplug, periféricos de uso eventual, firmware e recursos exigidos por atualizações e recuperação.

### Critérios de aceite E06 (todos pendentes)

| Critério | Evidência exigida |
| --- | --- |
| Gate e procedência | D01–D04 e E01 aceitos; inventário, versão de fonte, toolchain, config/diff K2→K3, manifestos, hashes e lista de alterações versionados; build local reproduzível na medida demonstrada. |
| Boot e armazenamento | Boot UEFI repetido, cold boot e reboot; initramfs correto, rootfs/ESP/subvolumes montados, sem falhas novas; seleção K0 e K2 funcional, recuperação/rollback comprovados sem perda de dados. |
| NVIDIA e desktop | Módulos e vermagic corretos, firmware e driver compatíveis; DRM/KMS, Plasma Wayland/XWayland, Vulkan, multilib e monitor 1080p/144 Hz funcionais; sem erros ou regressões relevantes. |
| Dispositivos e sistema | Testes de USB/hotplug, controles Xbox, rede/DHCP/DNS/HTTPS, Wi-Fi/Bluetooth quando presentes, áudio, armazenamento, energia/temperatura, suspensão e retomada quando suportadas e dentro do escopo. |
| Cargas reais | Steam/Proton e jogos, IA local e render selecionados; compatibilidade e estabilidade mantidas. Containers e outros recursos exigidos pelos workloads aprovados não podem regredir. |
| Desempenho | Comparação repetível K2/K3 com mesmos drivers, pacotes, configurações, energia/temperatura e workloads. Medir boot, CPU/RAM em repouso, throughput, frame times/FPS, latência, energia e estabilidade; registrar variabilidade e dados brutos. |
| Segurança e manutenção | Sem perda não autorizada de mecanismos de segurança; atualização do par kernel/NVIDIA, boot de fallback e recuperação testados; procedimento de reversão documentado. |
| Promoção | Limites de aceitação e regressão acordados antes da medição; aprovar somente ganhos ou redução de escopo comprovados sem regressão inaceitável. Autorizar explicitamente a alteração do padrão de boot. |

Metas numéricas, quantidade/duração das repetições e limites de regressão serão acordados no protocolo E01/E06 antes dos ensaios; não foram definidos nesta atualização. A remoção de drivers é um objetivo de especialização, não justificativa para publicar desempenho superior sem medições. K3 continua experimental enquanto faltar qualquer evidência obrigatória. K0 e K2 devem permanecer instaláveis/inicializáveis independentemente, e K1 continua sendo o kernel virtual.

Referências: [ROADMAP (D01–D04, E01–E06)](../ROADMAP.md), [NVIDIA/K2](fase-05-nvidia-k2.md) e [contrato de armazenamento e recuperação](contrato-armazenamento-recuperacao.md). A seção K3 é um plano futuro proposto a partir das decisões existentes, não uma configuração Kconfig validada nem autorização para compilação ou instalação.

**Limite:** a homologação QA v2 não valida K2 físico, K3 ou a próxima Core/Full. Ver `docs/qa-polkit-02.4.md` para evidências, hashes e limites.
