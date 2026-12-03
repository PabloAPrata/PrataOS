# **Projeto: Gentoo Performance Workstation**

A proposta é desenvolver nosso Gentoo personalizado integralmente como um projeto de engenharia de sistemas, utilizando o Windows atual como ambiente de construção e testes.

**Não faremos uma instalação convencional do Gentoo para depois começar a personalizá-lo.** Construiremos uma imagem de instalação própria, contendo um sistema previamente compilado, configurado e parcialmente validado.

Quando instalarmos fisicamente o sistema, a maior parte do trabalho já deverá estar concluída.

O projeto terá cinco princípios:

- Máximo desempenho para o hardware específico.
- Minimalismo de componentes desnecessários, não de consumo de recursos.
- Prioridade para jogos, IA local, navegação e renderização, nessa ordem.
- Experiência de utilização inspirada no macOS, utilizando COSMIC e Rust.
- Construção automatizada, versionada, reproduzível e recuperável.

# **1. Arquitetura consolidada**

| Componente                    | Tecnologia escolhida                                  |
| ----------------------------- | ----------------------------------------------------- |
| Distribuição base             | Gentoo AMD64                                          |
| Arquitetura alvo              | AMD Zen 3                                             |
| Biblioteca C                  | glibc                                                 |
| Compatibilidade               | Multilib 32/64 bits                                   |
| Gerenciamento de pacotes      | Portage                                               |
| Inicialização                 | systemd                                               |
| Kernel                        | Linux personalizado                                   |
| Escalonamento                 | Linux padrão + sched_ext experimental                 |
| Desktop                       | COSMIC                                                |
| Interface gráfica             | Wayland + XWayland                                    |
| GPU                           | NVIDIA Open Kernel Modules                            |
| Aceleração                    | Vulkan, CUDA, OptiX, NVENC e NVDEC                    |
| Áudio                         | PipeWire + WirePlumber                                |
| Armazenamento                 | Btrfs                                                 |
| Bootloader                    | systemd-boot                                          |
| Linguagens de desenvolvimento | Rust, Python e Bash                                   |
| Controle de versão            | Git                                                   |
| Construção da imagem          | Gentoo Catalyst + scripts próprios                    |
| Instalação                    | ISO personalizada com instalador automatizado         |
| Recuperação                   | Snapshots + kernel alternativo + mídia de recuperação |

### **Hardware-alvo**

| Hardware     | Especificação                                 |
| ------------ | --------------------------------------------- |
| CPU          | Ryzen 7 5700X — 8C/16T                        |
| GPU          | RTX 5060 Ti 16 GB Blackwell                   |
| RAM          | 32 GB DDR4-3200 CL16, dual channel, 4 módulos |
| Placa-mãe    | MSI B550M PRO-VDH                             |
| SSD          | Fanxiang S660 2 TB PCIe 4.0                   |
| Refrigeração | Water cooler 240 mm                           |
| Monitor      | Full HD 144 Hz                                |

Essa configuração será tratada como nossa plataforma de referência.

# **2. Estratégia de construção dentro do Windows**

Utilizaremos três ambientes diferentes, cada um com uma responsabilidade específica.

**Windows — máquina física**

Ambiente de desenvolvimento e orquestração

**WSL2**

Desenvolvimento, scripts e testes CUDA

**Gentoo Builder VM**

Compilação do sistema e geração de imagens

**Gentoo Custom ISO**

Sistema compilado + instalador + recuperação

**Gentoo Testing VM**

Instalação limpa, boot, desktop e validação

**Instalação física**

Ryzen 5700X + RTX 5060 Ti + NVMe

## **2.1. WSL2 — ambiente de desenvolvimento**

Utilizaremos o WSL2 para:

- Desenvolvimento dos scripts de construção.
- Gerenciamento do repositório Git.
- Desenvolvimento de aplicações em Rust.
- Testes de bibliotecas Python.
- Testes preliminares de CUDA e inteligência artificial.
- Automação de builds.
- Análise de logs e benchmarks.

O WSL2 não será nosso ambiente principal de validação do sistema operacional, pois utiliza um kernel específico e uma infraestrutura de virtualização da Microsoft.

## **2.2. Gentoo Builder VM — fábrica do sistema**

Uma máquina virtual Linux completa, executando Gentoo, será responsável por construir nosso sistema operacional.

Nela utilizaremos:

- Portage.
- GCC, LLVM e Rust.
- Catalyst.
- Chroot.
- Compilação do kernel.
- Construção de pacotes binários próprios.
- Empacotamento do sistema.
- Geração da ISO inicializável.

O Catalyst é particularmente adequado para esse projeto porque é a ferramenta do ecossistema Gentoo destinada à construção de stages personalizados e imagens de instalação.&#x20;

[image](https://www.google.com/s2/favicons?domain=https://emirror.d0a.io\&sz=32)

Gentoo wiki+1



## **2.3. Gentoo Testing VM — laboratório de validação**

Uma segunda máquina virtual, independente da primeira, receberá nossa ISO.

Isso permitirá comprovar que o sistema:

- Instala corretamente em um disco vazio.
- Inicializa via UEFI.
- Cria as partições adequadamente.
- Configura o systemd.
- Reconhece o hardware virtual.
- Inicia o ambiente COSMIC, dentro das limitações gráficas da VM.
- Instala e atualiza pacotes.
- Recupera-se de falhas.
- Não depende do ambiente em que foi compilado.

Essa separação é fundamental. Um sistema funcionar na máquina em que foi construído não significa que sua imagem de instalação funcione corretamente.

# **3. Preparação do ambiente de desenvolvimento**

## **3.1. Ferramentas instaladas no Windows**

| Ferramenta         | Finalidade                                |
| ------------------ | ----------------------------------------- |
| WSL2 + Ubuntu      | Desenvolvimento e testes computacionais   |
| VMware Workstation | Virtualização do Gentoo                   |
| Visual Studio Code | Desenvolvimento e edição de configurações |
| Git                | Versionamento                             |
| Windows Terminal   | Gerenciamento dos ambientes               |
| PowerShell         | Automação no Windows                      |
| Rufus ou Ventoy    | Teste da mídia de instalação              |
| HWiNFO             | Monitoramento do hardware                 |
| CapFrameX          | Benchmark de jogos no Windows             |
| CrystalDiskMark    | Benchmark do SSD                          |

Escolheria inicialmente o VMware Workstation pela disponibilidade de aceleração gráfica virtual para convidados Linux. O driver gráfico virtual da VMware possui suporte a OpenGL através do Mesa, embora isso não equivalha ao acesso direto à RTX 5060 Ti.&#x20;

[image](https://www.google.com/s2/favicons?domain=https://austriancoder.pages.freedesktop.org\&sz=32)

austriancoder.pages.freedesktop.org+1



Hyper-V e QEMU seriam alternativas, caso encontremos problemas de compatibilidade.

## **3.2. Distribuição dos recursos da máquina**

### **Gentoo Builder VM**

Configuração inicial da máquina de compilação

Processamento

# **12 vCPUs**

16 threads disponíveis

Memória

# **22 GB**

32 GB disponíveis

Disco virtual expansível

# **300 GB**

Firmware

# **UEFI**

### **Gentoo Testing VM**

Configuração inicial da máquina de testes

Processamento

# **8 vCPUs**

Memória

# **12 GB**

Disco virtual expansível

# **100 GB**

Firmware

# **UEFI**

Não executaremos as duas máquinas virtuais com essas alocações simultaneamente. Durante as compilações mais pesadas, também encerraremos o WSL2 quando não for necessário.

### **Espaço reservado para o projeto**

| Finalidade                       | Reserva estimada |
| -------------------------------- | ---------------- |
| Ambiente Builder                 | 300 GB           |
| Ambiente Testing                 | 100 GB           |
| Imagens ISO e versões anteriores | 80 GB            |
| WSL2 e ferramentas               | 30 GB            |
| Benchmarks e arquivos auxiliares | 40 GB            |
| **Reserva total planejada**      | **550 GB**       |

Os discos virtuais serão expansíveis, portanto não necessariamente ocuparão toda essa capacidade imediatamente. Precisaremos verificar o espaço livre real do seu SSD antes de iniciar.

# **4. Organização do projeto**

Não faremos alterações manuais sem registrá-las. Toda configuração relevante deverá estar em um repositório Git.

Nome provisório do projeto: `gentoo-performance`.

```
gentoo-performance/
│
├── README.md
├── CHANGELOG.md
├── Makefile
│
├── config/
│   ├── hardware/
│   │   ├── zen3.conf
│   │   ├── b550.conf
│   │   └── blackwell.conf
│   │
│   ├── portage/
│   │   ├── make.conf
│   │   ├── package.use/
│   │   ├── package.accept_keywords/
│   │   ├── package.env/
│   │   └── repos.conf/
│   │
│   ├── kernel/
│   │   ├── generic.config
│   │   ├── virtual.config
│   │   ├── physical.config
│   │   └── experimental.config
│   │
│   ├── systemd/
│   ├── cosmic/
│   ├── network/
│   ├── storage/
│   └── performance/
│
├── packages/
│   ├── base.txt
│   ├── desktop.txt
│   ├── gaming.txt
│   ├── ai.txt
│   ├── rendering.txt
│   └── development.txt
│
├── overlays/
│   └── performance-overlay/
│
├── patches/
│   ├── kernel/
│   └── packages/
│
├── build/
│   ├── bootstrap.sh
│   ├── build-rootfs.sh
│   ├── build-packages.sh
│   ├── build-kernel.sh
│   ├── build-stage4.sh
│   └── build-iso.sh
│
├── installer/
│   ├── disk.sh
│   ├── filesystem.sh
│   ├── deploy.sh
│   ├── bootloader.sh
│   └── firstboot.sh
│
├── catalyst/
│   ├── catalyst.conf
│   ├── stage4.spec
│   └── livecd.spec
│
├── apps/
│   ├── performance-daemon/
│   ├── cosmic-performance-applet/
│   ├── spotlight/
│   └── system-control/
│
├── tests/
│   ├── boot/
│   ├── installer/
│   ├── desktop/
│   ├── gaming/
│   ├── compute/
│   └── recovery/
│
├── benchmarks/
├── manifests/
├── docs/
└── artifacts/
```

Essa estrutura separa as configurações do sistema, os scripts de construção, os programas próprios e os artefatos gerados.

Os binários compilados, imagens ISO, caches, senhas e chaves privadas ficarão fora do versionamento normal do Git.

## **4.1. Pipeline automatizado**

Ao final do desenvolvimento, teremos comandos próprios semelhantes a estes:

```
make bootstrap
make rootfs
make packages
make kernel
make stage4
make iso
make test
make release
```

A ideia é que, posteriormente, seja possível reconstruir o sistema inteiro através de um único comando:

```
make release
```

Esses comandos são a interface que desenvolveremos para o projeto, não comandos existentes do Gentoo.

# **5. Estratégia de geração da imagem de instalação**

Esta será uma das decisões mais importantes do projeto.

Não criaremos simplesmente uma cópia do disco virtual. Isso poderia transportar configurações específicas da máquina virtual para seu computador físico.

Separaremos o sistema em quatro artefatos.

**Stage 4 personalizado**

gentoo-zen3-stage4.tar.zst

Sistema completo, compilado e configurado, pronto para ser extraído no SSD.

**Repositório de binários próprio**

binpkgs/

Pacotes já compilados para Zen 3, permitindo reinstalações e alterações sem recompilar tudo.

**ISO de instalação**

gentoo-performance-amd64.iso

Ambiente inicializável contendo nosso instalador e a imagem do sistema.

**ISO de recuperação**

gentoo-performance-rescue.iso

Ambiente independente para reparação, recuperação de snapshots e reinstalação do bootloader.

O Catalyst oferece suporte à construção de stages e imagens LiveCD/LiveGUI personalizadas. Nossa automação utilizará essa infraestrutura, acrescentando a lógica específica de instalação.&#x20;

[image](https://www.google.com/s2/favicons?domain=https://emirror.d0a.io\&sz=32)

Gentoo wiki+1



## **5.1. Como funcionará nossa ISO**

A instalação física consistirá principalmente em extrair nosso Stage 4, criar as configurações específicas da máquina e instalar o bootloader.

Não será necessário compilar o COSMIC, o GCC, o Firefox e todas as bibliotecas durante a instalação.

## **5.2. O que estará pronto na ISO**

| Componente              | Situação planejada                            |
| ----------------------- | --------------------------------------------- |
| Sistema base Gentoo     | Compilado                                     |
| Bibliotecas do sistema  | Compiladas                                    |
| Portage                 | Configurado                                   |
| USE Flags               | Configuradas                                  |
| Kernel personalizado    | Compilado                                     |
| Kernel de recuperação   | Incluído                                      |
| Driver NVIDIA           | Pré-compilado para os kernels correspondentes |
| COSMIC Desktop          | Instalado e configurado                       |
| PipeWire                | Configurado                                   |
| Steam                   | Incluído, conforme licenciamento              |
| Vulkan                  | Instalado                                     |
| CUDA                    | Instalado ou disponível no bundle de IA       |
| Aplicações nativas      | Instaladas                                    |
| Temas e atalhos         | Configurados                                  |
| Perfis de desempenho    | Configurados                                  |
| Snapshots               | Infraestrutura preparada                      |
| Usuário e senha         | Definidos durante a instalação                |
| Particionamento         | Definido durante a instalação                 |
| UUIDs e identificadores | Gerados durante a instalação                  |
| Modelos de IA           | Bundle opcional                               |
| Biblioteca de jogos     | Instalação posterior                          |

Separaria os modelos de IA e os arquivos de jogos da ISO principal para evitar reconstruir uma imagem enorme a cada alteração no sistema operacional.

# **6. Estratégia de compilação**

## **6.1. Compilar uma vez e reutilizar**

O Portage possui suporte nativo à geração de pacotes binários. Podemos compilar um pacote na Builder VM, armazená-lo e instalá-lo posteriormente sem repetir a compilação.&#x20;

[image](https://www.google.com/s2/favicons?domain=https://emirror.d0a.io\&sz=32)

Gentoo wiki+1



Configuração inicial:

```
COMMON_FLAGS="-march=znver3 -O2 -pipe"

CFLAGS="${COMMON_FLAGS}"
CXXFLAGS="${COMMON_FLAGS}"
FCFLAGS="${COMMON_FLAGS}"
FFLAGS="${COMMON_FLAGS}"

RUSTFLAGS="-C target-cpu=znver3"

MAKEOPTS="-j12"

FEATURES="buildpkg"

PKGDIR="/var/cache/binpkgs"
DISTDIR="/var/cache/distfiles"

VIDEO_CARDS="nvidia"
```

Os perfis de teste virtual utilizarão configurações gráficas adicionais, como Mesa com suporte ao dispositivo virtual.

### **Por que usar&#x20;**`znver3`**&#x20;e não&#x20;**`native`**?**

A máquina virtual pode apresentar um conjunto de instruções diferente daquele disponível no processador físico.

Ao utilizar explicitamente:

```
-march=znver3
```

estamos direcionando o código ao Ryzen 5700X, independentemente da identificação de CPU apresentada pelo hypervisor. Esse alvo é suportado pelo GCC.&#x20;

[image](https://www.google.com/s2/favicons?domain=https://gcc.gnu.org\&sz=32)

gcc.gnu.org+1



Entretanto, verificaremos se as instruções necessárias, incluindo AVX2 e FMA, estão efetivamente disponíveis no ambiente virtual. Caso contrário, programas recém-compilados poderão falhar durante a própria construção ou execução dos testes.

## **6.2. Três perfis de construção**

| Perfil         | Finalidade                                      |
| -------------- | ----------------------------------------------- |
| `generic`      | Mídia Live e recuperação, ampla compatibilidade |
| `zen3`         | Sistema principal otimizado para seu Ryzen      |
| `experimental` | Testes com LTO, PGO, BOLT e patches adicionais  |

O perfil experimental nunca substituirá automaticamente o perfil principal sem apresentar resultados melhores e estabilidade comprovada.

## **6.3. Versionamento e reprodutibilidade**

Cada build deverá registrar:

- Commit do repositório do projeto.
- Commit do repositório de pacotes Gentoo.
- Commit do overlay COSMIC.
- Versões do GCC, LLVM e Rust.
- Versão do kernel e patches.
- Versão dos drivers NVIDIA e CUDA.
- USE Flags e opções de compilação.
- Lista completa de pacotes.
- Hash SHA-256 dos artefatos.

Isso permitirá reconstruir a mesma configuração lógica. Reprodutibilidade binária byte a byte será uma meta adicional, não uma garantia inicial.

# **7. Roadmap de desenvolvimento**

Dividiremos o projeto em 16 fases. Cada fase terá um objetivo, entregáveis e critérios de aprovação. Não avançaremos para a instalação física enquanto os componentes essenciais não estiverem aprovados.

### **Controle de desenvolvimento**

0%

0 de 16 fases concluídas

00

Preparação e benchmarks do Windows

01

Construção do laboratório virtual

02

Gentoo base e Portage

03

Compilação e repositório de binários

04

Engenharia do kernel

05

Drivers e aceleração gráfica

06

COSMIC Desktop

07

Gaming Stack

08

Inteligência artificial local

09

Navegação e renderização

10

Armazenamento e segurança

11

Experiência macOS

12

Gerenciador de desempenho em Rust

13

Stage 4, instalador e ISO

14

Validação em máquinas virtuais

15

Instalação física e otimização final

## **Fase 00 — Preparação e benchmarks do Windows**

**Objetivo:** estabelecer uma referência objetiva para comparar nosso Linux com seu sistema atual.

| Tarefa                               | Ferramenta                                  |
| ------------------------------------ | ------------------------------------------- |
| Inventário completo do hardware      | HWiNFO                                      |
| Verificação da RAM e Infinity Fabric | ZenTimings                                  |
| Benchmark de CPU                     | Cinebench                                   |
| Benchmark de GPU                     | 3DMark ou benchmarks de jogos               |
| Benchmark de jogos                   | CapFrameX                                   |
| Benchmark do SSD                     | CrystalDiskMark                             |
| Benchmark de IA                      | llama-bench                                 |
| Benchmark de renderização            | Blender Benchmark                           |
| Monitoramento térmico                | HWiNFO                                      |
| Backup de dados                      | Disco externo ou armazenamento independente |

Registraremos FPS médio, 1% lows, 0,1% lows, frametime, temperaturas, frequências, potência, utilização da GPU e consumo de memória.

Também verificaremos a versão da BIOS, o estado do Resizable BAR, a velocidade negociada do PCIe, o FCLK e a integridade do SSD.

**Critério de aprovação:** benchmarks registrados, hardware estável e backup verificável dos dados importantes.

## **Fase 01 — Construção do laboratório virtual**

**Objetivo:** criar o ambiente isolado de desenvolvimento.

Tarefas:

- Instalar WSL2 e Ubuntu.
- Instalar o hypervisor.
- Criar as máquinas Builder e Testing.
- Configurar UEFI e discos virtuais.
- Instalar o Gentoo oficial na Builder VM.
- Configurar acesso por SSH e Git.
- Testar suporte a AVX2, FMA e demais instruções relevantes.
- Criar snapshot inicial da Builder VM.

**Entregável:** Gentoo Builder funcional e ambiente de testes independente.

O sistema de compilação permanecerá em um sistema de arquivos Linux dentro da VM, evitando compilar diretamente em diretórios NTFS compartilhados com o Windows.

## **Fase 02 — Gentoo base e Portage**

**Objetivo:** construir nosso primeiro sistema raiz personalizado.

Partiremos de um Stage 3 oficial AMD64 com systemd, glibc e multilib.

Configurações:

| Área          | Trabalho                                    |
| ------------- | ------------------------------------------- |
| Portage       | Perfil, repositórios e flags                |
| CPU           | Alvo Zen 3 e CPU_FLAGS_X86                  |
| Localização   | Português brasileiro e UTF-8                |
| Fuso horário  | America/Sao_Paulo                           |
| Rede          | NetworkManager                              |
| Inicialização | systemd                                     |
| Segurança     | Polkit, firewall e permissões               |
| Usuários      | Estrutura para criação durante a instalação |
| Logs          | Journald com limites adequados              |
| Atualizações  | Política de pacotes estáveis                |

Utilizaremos `cpuid2cpuflags` no hardware físico, complementando com as informações conhecidas do processador para não depender exclusivamente da CPU apresentada na VM.

**Critério de aprovação:** sistema raiz funcional, resolução correta de dependências e ausência de serviços desnecessários.

## **Fase 03 — Compilação e repositório de binários**

**Objetivo:** construir os componentes reutilizáveis do sistema.

Ordem inicial de trabalho:

1. Toolchain: GCC, binutils, glibc, LLVM e Rust.
2. Sistema base: systemd, Coreutils, Bash e bibliotecas.
3. Infraestrutura gráfica: Mesa, DRM, Wayland e Vulkan.
4. Infraestrutura multimídia: PipeWire e FFmpeg.
5. Desktop: COSMIC e suas dependências.
6. Aplicações de jogos, IA, navegação e produtividade.

Executaremos inicialmente uma configuração conservadora de compilação, mantendo o controle de versões e dependências.

Exemplos de comandos que serão incorporados aos scripts:

```
emerge --pretend --verbose --update --deep --newuse @world
```

```
emerge --ask --update --deep --newuse @world
```

```
emerge --ask --emptytree @world
```

O último comando recompila a árvore de dependências do conjunto selecionado. Será usado em builds controlados, não indiscriminadamente.

**Entregável:** repositório privado de pacotes binários otimizados e manifesto de construção.

## **Fase 04 — Engenharia do kernel**

**Objetivo:** construir kernels direcionados para nossa plataforma sem comprometer a recuperação do sistema.

### **Variantes do kernel**

**K0 — Recovery**

Recuperação

Kernel abrangente para instalação e recuperação

**K1 — Virtual**

Laboratório

Drivers VMware, VirtIO ou Hyper-V

**K2 — Zen 3**

Produção

Kernel personalizado para o computador físico

**K3 — Experimental**

Experimental

Patches, sched_ext e ajustes avançados

O kernel físico será construído com base no inventário de hardware e em uma configuração conhecida e funcional do Gentoo.

Não utilizaremos `make localmodconfig` dentro da VM para gerar diretamente o kernel físico, porque ele selecionaria os módulos carregados pelo hardware virtual, e não os necessários à sua MSI B550M PRO-VDH.

### **Áreas de otimização**

| Área          | Configurações a avaliar          |
| ------------- | -------------------------------- |
| CPU           | Zen 3, SMT e AMD P-State         |
| Preempção     | Dynamic Preemption               |
| Timer         | 250 Hz contra 1000 Hz            |
| Scheduler     | EEVDF e sched_ext                |
| Memória       | THP, Huge Pages e PSI            |
| I/O           | io_uring e NVMe multiqueue       |
| PCIe          | MSI/MSI-X e gerenciamento PCI    |
| Virtualização | KVM AMD e IOMMU                  |
| Segurança     | Mitigações, seccomp e namespaces |
| Profiling     | perf, eBPF e tracing seletivo    |

Manteremos os drivers de vídeo virtual no kernel de testes, e os drivers físicos necessários no kernel de produção.

Os módulos NVIDIA serão compilados separadamente para cada kernel que os utilizará. Também geraremos initramfs compatíveis, incluindo microcódigo AMD e os componentes necessários ao armazenamento e à recuperação.

**Critério de aprovação:** kernels compilados sem erros, kernel virtual inicializando corretamente e kernel físico empacotado com seus módulos correspondentes.

## **Fase 05 — Drivers e aceleração gráfica**

**Objetivo:** preparar toda a infraestrutura NVIDIA e gráfica.

| Componente       | Configuração                           |
| ---------------- | -------------------------------------- |
| NVIDIA           | Driver compatível com Blackwell        |
| Módulo do kernel | NVIDIA Open Kernel Modules             |
| CUDA             | Toolchain compatível com SM 12.0       |
| Vulkan           | Loader e bibliotecas NVIDIA            |
| OpenGL           | GLVND                                  |
| Wayland          | DRM KMS e sincronização explícita      |
| XWayland         | Compatibilidade com jogos e aplicações |
| Multilib         | Bibliotecas gráficas 32 e 64 bits      |
| Vídeo            | NVENC e NVDEC                          |
| Mesa             | Renderização virtual e fallback        |

A compilação e o empacotamento dos módulos NVIDIA podem ser feitos na Builder VM, mesmo sem a RTX disponível diretamente ao sistema convidado.

O carregamento real desses módulos e a validação do driver dependerão da execução física.

## **Fase 06 — COSMIC Desktop**

**Objetivo:** construir nosso ambiente gráfico principal.

O COSMIC pode ser instalado no Gentoo através de um overlay adicional, conforme documentado pelo próprio projeto. Alguns pacotes podem exigir keywords de teste.&#x20;

[image](https://www.google.com/s2/favicons?domain=https://github.com\&sz=32)

GitHub+1



Não habilitaremos pacotes instáveis para todo o sistema apenas para instalar o COSMIC. Faremos exceções específicas e versionadas.

### **Interface pretendida**

[COSMIC DE’s First Seven Months - System76 Blog](https://images.openai.com/static-rsc-4/wYepjFp8xpgO4N0fgNdGLuH8KlA6Ag2UUx5530JWhC6M0glqKz9kDg7NUQet2ZQjYtspJxvFyR-y0llBY4s12sgSOLKIcDNl8YQtYNGI5doLBqG0wv9R420-MTFb5soSpC5M0s0awtJ9HKtvPMriqoLIk8c3NMk9fyG9bvOZpcQ?purpose=inline)

[COSMIC Alpha 6: Big Leaps Forward - System76 Blog](https://images.openai.com/static-rsc-4/JdVeTt7nngFUGzDOh0M4s1oWzRIYJUiuf8w7i2xMkFIllG1rHOEF30MbtgTfSuAIo8PCU1TpW7X5H6KdhGzeVZRStWlUo2FIuoJOj97gjTgk6iJWumURRATMbIP7P-dI5tPVZReK6EOH5mHnTJY4bIpSDo43TZk2AcyDVZ-8DrI?purpose=inline)

[COSMIC Desktop Environment Review: A System 76 Promo Project or Future GNOME Alternative](https://images.openai.com/static-rsc-4/RBrmi96ZxqaRsu0r1u1gtKPAikT-5tniQLIDdJIrIQkwY7jy6fhlucAq39Qm3ymyocxU3ub4tZC9nChhWliORXFNo7PqtGior2kjp2rvt5916DnuyqMSAzHFT_TLsKbCCD4fws2Mq3-qe30sE3Fkzub-B9wf9fLNR6x3vdFZMl8?purpose=inline)

14

Configuração inicial:

| Componente           | Trabalho                            |
| -------------------- | ----------------------------------- |
| cosmic-comp          | Compositor Wayland                  |
| cosmic-session       | Gerenciamento da sessão             |
| cosmic-greeter       | Login gráfico                       |
| cosmic-panel         | Barra superior e applets            |
| cosmic-launcher      | Pesquisa e lançamento de aplicações |
| cosmic-files         | Gerenciador de arquivos             |
| cosmic-settings      | Configurações                       |
| cosmic-terminal      | Terminal                            |
| cosmic-edit          | Editor de texto                     |
| cosmic-workspaces    | Gerenciamento de desktops           |
| cosmic-notifications | Notificações                        |

Definiremos configurações padrão para novos usuários, evitando depender do diretório pessoal de um usuário criado na Builder VM.

**Critério de aprovação:** desktop inicializando na Testing VM, navegação funcional, atalhos, notificações, aplicativos e gerenciamento de sessão funcionando.

## **Fase 07 — Gaming Stack**

**Objetivo:** preparar a infraestrutura completa para jogos.

| Pacote ou tecnologia       | Função                                |
| -------------------------- | ------------------------------------- |
| Steam                      | Gerenciamento de jogos                |
| Proton                     | Compatibilidade Windows               |
| ProtonUp-Qt ou equivalente | Gerenciamento de versões alternativas |
| DXVK                       | DirectX para Vulkan                   |
| VKD3D-Proton               | DirectX 12                            |
| Gamescope                  | Sessões especializadas de jogos       |
| GameMode                   | Gerenciamento de desempenho           |
| MangoHud                   | Monitoramento de FPS e frametime      |
| Lutris                     | Jogos de outras plataformas           |
| Wine                       | Compatibilidade adicional             |
| SDL                        | Infraestrutura multimídia             |
| Gamepad e udev             | Suporte a controles                   |

Também criaremos uma matriz de compatibilidade para os jogos que você utiliza.

Testaremos posteriormente:

- Vulkan nativo.
- DirectX via DXVK e VKD3D.
- DLSS e Ray Tracing.
- NVIDIA Reflex.
- VRR, se seu monitor suportar.
- Shader cache.
- Áudio e microfone.
- Controles.
- Anticheat.

A VM servirá para verificar instalação, dependências e inicialização de aplicações. Não será utilizada para concluir que os FPS serão melhores ou piores do que no Windows.

## **Fase 08 — Inteligência artificial local**

**Objetivo:** aproveitar plenamente os 16 GB de VRAM da RTX 5060 Ti.

**RTX 5060 Ti — Blackwell**

16 GB VRAM · SM 12.0

**CUDA · cuBLAS · cuDNN · TensorRT**

**llama.cpp**

LLMs quantizados

**PyTorch**

Framework computacional

**Ollama**

Gerenciamento de modelos

**ComfyUI**

Geração de imagens

**Aplicações e integração com o COSMIC**

Assistente local, automações e ferramentas próprias

Aqui o WSL2 terá um papel especialmente importante. Ele permite utilizar a RTX através do driver NVIDIA instalado no Windows e testar cargas CUDA reais antes da migração.

A NVIDIA orienta que não se instale o driver gráfico Linux convencional dentro do WSL2, pois o acesso à GPU é fornecido pelo driver do Windows.&#x20;

[image](https://www.google.com/s2/favicons?domain=https://docs.nvidia.com\&sz=32)

CUDA on WSL 13.5 documentation+1



Os testes preliminares incluirão:

```
nvidia-smi
```

```
import torchprint(torch.cuda.is_available())print(torch.cuda.get_device_name(0))print(torch.cuda.get_device_capability(0))
```

Para o `llama.cpp`, prepararemos uma configuração de build semelhante a:

```
cmake -S . -B build \
  -DGGML_CUDA=ON \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_CUDA_ARCHITECTURES=120

cmake --build build -j12
```

A compatibilidade das opções será validada para a versão efetivamente selecionada.

Usaremos ambientes Python isolados e arquivos de dependências versionados para impedir que bibliotecas de IA interfiram nas dependências do sistema operacional.

**Critério de aprovação:** execução CUDA funcional no WSL2, ambientes de IA reproduzíveis e stack correspondente preparada no Gentoo.

## **Fase 09 — Navegação e renderização**

**Objetivo:** maximizar o desempenho das duas prioridades restantes.

| Aplicação               | Estratégia                                   |
| ----------------------- | -------------------------------------------- |
| Firefox                 | PGO e LTO, conforme suporte do pacote        |
| Chromium                | Avaliação entre binário e compilação própria |
| FFmpeg                  | SIMD, NVENC, NVDEC e CUDA                    |
| Blender                 | CUDA e OptiX                                 |
| Kdenlive ou equivalente | Edição de vídeos                             |
| mpv                     | Reprodução acelerada por hardware            |
| OBS Studio              | Captura e codificação por GPU                |

Verificaremos se as aplicações efetivamente utilizam a GPU. Ter aceleração por hardware disponível não significa que todos os programas estejam configurados para utilizá-la.

## **Fase 10 — Armazenamento e segurança**

**Objetivo:** preparar o sistema de arquivos, recuperação e manutenção.

### **Estrutura física proposta**

### **Fanxiang S660 — 2 TB**

Exemplo de instalação exclusivamente Linux, após migração completa.

Btrfs

Representação ilustrativa, não proporcional.

**EFI**

2 GiB

**Btrfs**

Restante do SSD

@root

Sistema operacional

@home

Arquivos pessoais

@games

Steam e jogos

@ai

Modelos de IA

@render

Projetos de vídeo

@cache

Caches e arquivos temporários

@snapshots

Snapshots do sistema

@swap

Swapfile compatível com Btrfs

Os subvolumes compartilharão a capacidade do Btrfs, sem tamanhos fixos. A swapfile será criada com os requisitos específicos do Btrfs, incluindo ausência de compressão e CoW para o arquivo.

Se mantivermos dual boot, a estrutura será adaptada para preservar as partições Windows existentes.

Também implementaremos Snapper ou ferramenta equivalente, backups externos, TRIM periódico, monitoramento SMART/NVMe, firewall e opção de criptografia LUKS2.

Snapshots não substituem backups externos.

## **Fase 11 — Experiência inspirada no macOS**

**Objetivo:** transformar o COSMIC em um ambiente de produtividade integrado, não apenas reproduzir a aparência do macOS.

[Domina la Barra de Menús de tu Mac: Tutorial Completo](https://images.openai.com/static-rsc-4/23LGUa-80v_PvVQvvm4U7ZDFFQ809ncCofi8Yw92bKWj1Ag9GxTlvhICttEsvUpTaebgacigVMoH8Dt4F-rfEzHo14_JFdrliR78z60YX_3j0J78JoKebnwZJnqlTC0gMNACIPmrIRKDCx7Q-nIHlYU_hm5xDcNJldCUvozStTs?purpose=inline)

[9 MacBook keyboard shortcuts you need to know first](https://images.openai.com/static-rsc-4/7-iX5LyR0OlWlz9IA7ullKVhdPHxxVc2wav_6ejPxNUs-QsbhXe8Lr-IG6tFXn-VVuULJn7AhMavHIGVyreksehIMrk3ZvEGUnYaQ9sLWap-GWA9nlnkXMGu9hc0jYF6WKeMdM6jFyEfYNFB1X8ksiGBF5Cx_4JkSTUrw6-F1fg?purpose=inline)

[Use o painel de Pré-visualização no Finder no Mac - Suporte da Apple (BR)](https://images.openai.com/static-rsc-4/xqJ7PuZHxqXpSBwkhuPuimzcUrq0cZlb_UOGa2XL4uAfck8i71AF7Gjy0koC3A-EAcA_tKw0lWhwD-eX1u8HAf-TU8IuxU_2s4q6aqOf154RrJKXOEYCgyv_De9qreTFbcFlOhB1e0WxuMLh-xWw96S2ZLvviOni5AO_G2p6JPA?purpose=inline)

6

| Funcionalidade      | Implementação                     | Prioridade   |
| ------------------- | --------------------------------- | ------------ |
| Dock                | COSMIC Dock                       | Alta         |
| Barra superior      | COSMIC Panel                      | Alta         |
| Spotlight           | Launcher + indexador próprio      | Alta         |
| Mission Control     | COSMIC Workspaces                 | Alta         |
| Finder              | COSMIC Files                      | Alta         |
| Quick Look          | Preview integrado e extensões     | Alta         |
| Spaces              | Workspaces                        | Alta         |
| Control Center      | Applet personalizado              | Alta         |
| AirDrop             | LocalSend                         | Média        |
| Time Machine        | Btrfs + Restic                    | Alta         |
| FileVault           | LUKS2                             | Média        |
| Keychain            | Secret Service                    | Alta         |
| Automator           | Motor de automações próprio       | Média        |
| Activity Monitor    | Monitor desenvolvido em Rust      | Média        |
| Stage Manager       | Gerenciamento de janelas COSMIC   | Média        |
| Universal Clipboard | Integração própria ou KDE Connect | Baixa        |
| Apple Intelligence  | Assistente de IA local            | Experimental |

Priorizaremos funcionalidades já existentes no COSMIC. Desenvolveremos componentes próprios somente quando não houver uma solução adequada.

### **Aplicações próprias**

**Spotlight Engine**

Pesquisa de arquivos, aplicações, documentos, cálculos, comandos e integração com IA local.

Rust · Tantivy · SQLite · libcosmic

**System Control Center**

Controle de áudio, rede, monitores, desempenho, GPU e serviços.

Rust · D-Bus · libcosmic

**System Monitor**

Monitoramento de CPU, GPU, RAM, VRAM, SSD, temperaturas e processos.

Rust · NVML · sysfs · libcosmic

**Automation Engine**

Automações locais, gatilhos, atalhos e execução de tarefas.

Rust · Tokio · systemd · D-Bus

**Local Intelligence**

Assistente integrado ao desktop, utilizando modelos executados na RTX 5060 Ti.

Rust · llama.cpp · CUDA · libcosmic

Essas aplicações serão empacotadas através de nosso próprio overlay Gentoo. Dessa maneira, poderão ser instaladas, atualizadas e removidas pelo Portage.

## **Fase 12 — Gerenciador de desempenho em Rust**

**Objetivo:** desenvolver um componente central que adapte o comportamento do sistema à atividade executada.

Nome provisório: `Performance Engine`.

Esse serviço poderá utilizar interfaces do kernel, systemd, cgroups, D-Bus e NVIDIA para coordenar os recursos do computador.

### **Protótipo conceitual da interface**

## **Performance Engine**

Protótipo

Gaming

AI Compute

Desktop

Rendering

CPU

Baixa latência

GPU

Gráficos prioritários

Scheduler

Gaming, se validado

Inteligência artificial

Descarregar modelos ociosos

Armazenamento

Priorizar tarefas interativas

Indexação

Pausada

Maximizar estabilidade de FPS e reduzir frametime.

Simulação da interface. Os controles acima não alteram o desempenho real do computador.

O serviço também poderá detectar automaticamente a execução de jogos ou cargas de IA e sugerir a alteração de perfil.

Não desenvolveremos um novo escalonador de CPU do zero inicialmente. Utilizaremos mecanismos existentes e mediremos seus resultados.

# **8. Construção do instalador personalizado**

## **Fase 13 — Stage 4, instalador e ISO**

Inicialmente, desenvolveremos um instalador em Bash, com validação rigorosa das operações. Posteriormente, poderemos criar uma interface gráfica em Rust usando libcosmic.

### **Fluxo de instalação**

1

**Inicialização pelo pendrive**

UEFI + ambiente Live

2

**Detecção de hardware**

CPU, GPU, memória, NVMe e rede

3

**Seleção do disco e modo de instalação**

Instalação limpa, dual boot ou recuperação

4

**Configuração do sistema**

Usuário, senha, hostname e criptografia

5

**Confirmação das alterações no disco**

Exibição das partições que serão afetadas

6

**Extração do Stage 4**

Sistema previamente compilado

7

**Configuração específica da máquina**

fstab, UUIDs, initramfs e serviços

8

**Instalação do bootloader**

systemd-boot e entradas de recuperação

9

**Verificação da instalação**

Integridade, permissões e arquivos essenciais

10

**Reinicialização**

Primeiro login no COSMIC

### **Segurança do instalador**

O instalador deverá obrigatoriamente validar a identidade e capacidade do disco escolhido, verificar partições existentes, detectar instalações Windows, exibir operações destrutivas, verificar a integridade do Stage 4 e registrar os logs de instalação.

Nenhuma formatação será executada automaticamente sem confirmação explícita.

Também não incluiremos senhas, identificadores de máquina ou chaves SSH privadas provenientes do ambiente Builder. O systemd recomenda que imagens reutilizáveis não contenham um `machine-id` previamente associado à máquina de construção.&#x20;

[image](https://www.google.com/s2/favicons?domain=https://www.freedesktop.org\&sz=32)

Freedesktop



## **8.1. Edições da imagem**

Produziremos três edições.

### **Performance Core**

# **4–8 GB**

Estimativa inicial de tamanho

Sistema base, COSMIC, drivers, ferramentas essenciais e kernel.

### **Performance Full**

# **10–25 GB**

Estimativa inicial de tamanho

Core + gaming + IA + renderização + ferramentas de desenvolvimento.

### **Performance Recovery**

# **1–2 GB**

Estimativa inicial de tamanho

Kernel abrangente e ferramentas de recuperação.

Os tamanhos reais dependerão dos pacotes e da compressão utilizada. Utilizaremos uma mídia que suporte arquivos maiores que 4 GB, evitando as limitações do FAT32 para armazenar a ISO completa.

A edição Full será nossa principal imagem de migração, com a intenção de realizar a instalação básica sem internet. Logins, downloads de jogos, modelos de IA e eventuais componentes sujeitos a restrições de distribuição poderão exigir conexão posteriormente.

# **9. Validação antes da instalação física**

## **Fase 14 — Quality Assurance**

Esta fase será dedicada a tentar encontrar falhas no sistema antes de substituir o Windows.

### **Matriz de testes**

| Teste                     | Ambiente        | Validação |
| ------------------------- | --------------- | --------- |
| Compilação do sistema     | Builder VM      | Completa  |
| Resolução de dependências | Builder VM      | Completa  |
| Compilação do kernel      | Builder VM      | Completa  |
| Geração do Stage 4        | Builder VM      | Completa  |
| Geração da ISO            | Builder VM      | Completa  |
| Boot da ISO via UEFI      | Testing VM      | Completa  |
| Instalação em disco vazio | Testing VM      | Completa  |
| Instalação sem internet   | Testing VM      | Completa  |
| Boot do Gentoo            | Testing VM      | Completa  |
| Inicialização do COSMIC   | Testing VM      | Parcial   |
| Atalhos e funcionalidades | Testing VM      | Parcial   |
| Atualizações Portage      | Testing VM      | Completa  |
| Snapshots Btrfs           | Testing VM      | Completa  |
| Recuperação do boot       | Testing VM      | Completa  |
| Testes unitários em Rust  | WSL2 / VM       | Completa  |
| CUDA na RTX 5060 Ti       | WSL2            | Parcial   |
| Driver NVIDIA nativo      | Hardware físico | Pendente  |
| FPS de jogos              | Hardware físico | Pendente  |
| Latência do kernel        | Hardware físico | Pendente  |
| Resizable BAR             | Hardware físico | Pendente  |
| Monitor a 144 Hz e VRR    | Hardware físico | Pendente  |
| Temperaturas e boost      | Hardware físico | Pendente  |

A coluna de validação indica o que poderá ser efetivamente testado em cada ambiente, e não testes que já foram realizados.

### **Limitação fundamental**

Não conseguiremos validar totalmente o sistema gráfico NVIDIA nativo dentro do Windows utilizando uma VM convencional.

A Microsoft não oferece suporte oficial ao passthrough DDA ou GPU-P convencional para sistemas Windows cliente e hardware desktop como o seu.&#x20;

[image](https://www.google.com/s2/favicons?domain=https://learn.microsoft.com\&sz=32)

Microsoft Learn+1



Portanto, não tornaremos o projeto dependente de soluções experimentais de passthrough da sua única RTX.

O WSL2 permitirá validar a parte computacional, mas não substituirá os testes de driver NVIDIA, Wayland, Vulkan e desempenho de jogos realizados diretamente no Gentoo físico.

# **10. Versionamento das releases**

Adotaremos uma progressão de versões para controlar a evolução do sistema.

1. **v0.1 — Foundation**

   Gentoo base, Portage, Zen 3 e ambiente de compilação.
2. **v0.2 — Kernel**

   Kernels virtual, físico e de recuperação.
3. **v0.3 — Desktop**

   COSMIC, Wayland, áudio, rede e aplicações essenciais.
4. **v0.4 — Gaming**

   Steam, Proton, Vulkan e ferramentas de desempenho.
5. **v0.5 — Compute**

   CUDA, PyTorch, llama.cpp e renderização.
6. **v0.6 — Installer**

   Stage 4, instalador automatizado e primeira ISO.
7. **v0.7 — Native Experience**

   Recursos inspirados no macOS e aplicações próprias.
8. **v0.8 — Performance Engine**

   Perfis dinâmicos de desempenho e integração com COSMIC.
9. **v0.9 — Release Candidate**

   Testes de instalação, recuperação e validação virtual.
10. **v1.0 — Production**

    Instalação física, benchmarks e aprovação do hardware real.

Não precisaremos concluir todas as aplicações próprias para considerar a primeira versão utilizável. O desenvolvimento da experiência macOS poderá continuar depois da migração.

# **11. Instalação física e migração do Windows**

## **Fase 15 — Bare Metal**

Não apagaria o Windows imediatamente. Existe uma etapa intermediária que permite verificar a compatibilidade real antes de comprometer sua instalação atual.

| Etapa | Procedimento                                                 |
| ----- | ------------------------------------------------------------ |
| 1     | Realizar backup externo dos arquivos e chaves importantes    |
| 2     | Gerar e verificar a ISO personalizada                        |
| 3     | Criar o pendrive inicializável                               |
| 4     | Inicializar fisicamente pelo pendrive                        |
| 5     | Testar reconhecimento de CPU, GPU, rede, SSD e periféricos   |
| 6     | Validar boot e driver NVIDIA em uma imagem Live apropriada   |
| 7     | Instalar inicialmente em partição separada ou SSD secundário |
| 8     | Testar Gentoo diretamente no hardware                        |
| 9     | Comparar desempenho com Windows                              |
| 10    | Migrar arquivos e aplicações                                 |
| 11    | Remover Windows somente após aprovação                       |

Caso o Windows utilize BitLocker ou criptografia de dispositivo, salvaremos a chave de recuperação e verificaremos o estado da criptografia antes de alterar partições ou configurações UEFI.

Também verificaremos Secure Boot. Poderemos implementar assinatura própria dos kernels e módulos NVIDIA ou utilizar temporariamente um ambiente de testes com Secure Boot desabilitado mediante decisão explícita.

# **12. Metodologia de otimização de desempenho**

A construção do sistema não terminará quando o COSMIC iniciar. O objetivo final é obter melhorias mensuráveis.

Compararemos quatro configurações:

Referência A

**Windows atual**

Desempenho original

Referência B

**Gentoo padrão**

Sem otimizações agressivas

Referência C

**Gentoo Zen 3**

Compilação e kernel personalizados

Referência D

**Gentoo Experimental**

PGO, LTO, sched_ext e ajustes

O CachyOS também poderá ser utilizado como referência externa para evitar que gastemos tempo desenvolvendo otimizações que não entreguem resultados competitivos.

## **Métricas de desempenho**

| Métrica                         | Peso inicial proposto |
| ------------------------------- | --------------------- |
| FPS e estabilidade de frametime | 30%                   |
| Desempenho de IA local          | 25%                   |
| Responsividade e navegação      | 15%                   |
| Renderização de vídeos          | 10%                   |
| Desempenho computacional geral  | 10%                   |
| Estabilidade do sistema         | 5%                    |
| Desempenho do armazenamento     | 5%                    |

Esses pesos servirão para comparar configurações que apresentem resultados diferentes. A estabilidade mínima será obrigatória independentemente da pontuação.

### **Ferramenta de avaliação comparativa**

### **Gentoo Performance Index**

Calculadora para os futuros benchmarks. Os valores iniciais são ilustrativos e não correspondem a medições reais.

Métrica

Referência

Gentoo

Jogos

FPS médio

IA local

tokens/s

Navegação

pontuação

Renderização

segundos

Computação

pontuação

Estabilidade

pontuação

Armazenamento

MB/s

Índice de referência

# **100**

Índice Gentoo

# **100.00**

0.00% de diferença no índice ponderado

Redefinir valores

Cada otimização será avaliada individualmente. Se um scheduler, opção de compilação ou ajuste de kernel piorar os resultados, será descartado.

Não presumiremos que uma otimização seja boa apenas porque é utilizada por uma distribuição focada em desempenho.

# **13. Cronograma lógico de dependências**

### **Mapa de desenvolvimento**

## **Esforço estimado por área**

Distribuição aproximada do esforço de desenvolvimento, não uma previsão de duração.

Ambiente e sistema base

**10%**

Kernel e otimizações

**15%**

COSMIC e infraestrutura gráfica

**15%**

Gaming, IA e multimídia

**15%**

Aplicações próprias em Rust

**20%**

Instalador e geração da ISO

**10%**

Testes e validação física

**15%**

# **14. Definição de sucesso do projeto**

O sistema somente será considerado concluído quando atender aos seguintes requisitos.

### **Critérios de aprovação — v1.0**

0/20

**Construção**

Sistema compilado para Zen 3

Repositório binário próprio

Configurações versionadas

Pipeline automatizado

**Instalação**

ISO inicializável via UEFI

Instalação básica offline

Instalador validado em disco virtual vazio

Kernel alternativo e recuperação

**Desktop**

COSMIC funcional

Wayland e NVIDIA funcionando

Áudio e periféricos funcionando

Monitor configurado a 144 Hz

**Desempenho**

Steam e Proton funcionais

CUDA nativo funcional

Renderização acelerada

Benchmarks comparativos registrados

**Confiabilidade**

Atualizações testadas

Snapshots e recuperação testados

Segurança preservada

Estabilidade comprovada no hardware físico

# **15. Documentação técnica de referência**

Utilizaremos prioritariamente a documentação oficial e os repositórios dos projetos.

| Projeto      | Documentação                                                                                     |
| ------------ | ------------------------------------------------------------------------------------------------ |
| Gentoo       | [Gentoo Handbook](https://wiki.gentoo.org/wiki/Handbook:AMD64?utm_source=chatgpt.com)            |
| Portage      | [Binary Package Guide](https://wiki.gentoo.org/wiki/Binary_package_guide?utm_source=chatgpt.com) |
| Catalyst     | [Gentoo Catalyst](https://github.com/gentoo/catalyst?utm_source=chatgpt.com)                     |
| COSMIC       | [COSMIC Epoch](https://github.com/pop-os/cosmic-epoch?utm_source=chatgpt.com)                    |
| libcosmic    | [libcosmic](https://github.com/pop-os/libcosmic?utm_source=chatgpt.com)                          |
| Kernel Linux | [Kernel Documentation](https://docs.kernel.org/?utm_source=chatgpt.com)                          |
| Schedulers   | [sched_ext](https://docs.kernel.org/scheduler/sched-ext.html?utm_source=chatgpt.com)             |
| CUDA         | [NVIDIA CUDA Documentation](https://docs.nvidia.com/cuda/?utm_source=chatgpt.com)                |
| CUDA WSL     | [NVIDIA WSL Guide](https://docs.nvidia.com/cuda/wsl-user-guide/?utm_source=chatgpt.com)          |
| Proton       | [Valve Proton](https://github.com/ValveSoftware/Proton?utm_source=chatgpt.com)                   |
| IA local     | [llama.cpp](https://github.com/ggml-org/llama.cpp?utm_source=chatgpt.com)                        |
| Btrfs        | [Btrfs Documentation](https://btrfs.readthedocs.io/?utm_source=chatgpt.com)                      |

# **16. Primeira etapa prática**

Começaremos pela preparação do Windows e pelo inventário completo do hardware, sem fazer alterações destrutivas.

Abra o PowerShell como administrador e execute os comandos abaixo para obter as informações necessárias.

**Identificação do Windows:**

```
Get-ComputerInfo | Select-Object WindowsProductName,
WindowsVersion, OsBuildNumber, OsArchitecture
```

**Informações da BIOS:**

```
Get-CimInstance Win32_BIOS |
Select-Object Manufacturer, SMBIOSBIOSVersion, ReleaseDate
```

**Identificação da placa-mãe:**

```
Get-CimInstance Win32_BaseBoard |
Select-Object Manufacturer, Product, Version
```

**Identificação detalhada da RAM:**

```
Get-CimInstance Win32_PhysicalMemory |
Select-Object Manufacturer, PartNumber, Capacity,
Speed, ConfiguredClockSpeed, DeviceLocator
```

**Armazenamento disponível:**

```
Get-PhysicalDisk |
Select-Object FriendlyName, MediaType, BusType,
Size, HealthStatus
```

```
Get-Volume |
Select-Object DriveLetter, FileSystem, Size, SizeRemaining
```

**GPU e driver NVIDIA:**

```
nvidia-smi
```

**Virtualização:**

```
Get-CimInstance Win32_Processor |
Select-Object Name, NumberOfCores,
NumberOfLogicalProcessors,
VirtualizationFirmwareEnabled,
SecondLevelAddressTranslationExtensions
```

**Situação do WSL:**

```
wsl --status
wsl --list --verbose
```

Esses comandos são de diagnóstico. A ausência de algum componente, como WSL ou `nvidia-smi`, não impede a preparação posterior.

A versão do Windows, o espaço livre do SSD, a BIOS e o suporte à virtualização são as últimas informações essenciais para definir nosso laboratório.

# **Resumo do projeto**

# **Gentoo Performance Workstation**

Especificação do projeto — v1.0 planejada

Base

Gentoo AMD64 multilib

CPU Target

AMD Zen 3

GPU Target

NVIDIA Blackwell

Desktop

COSMIC / Rust

Kernel

Personalizado e modular

Construção

Dentro do Windows

Virtualização

WSL2 + VMware

Empacotamento

Portage + Catalyst

Distribuição

ISO personalizada

Experiência

Inspirada no macOS

Prioridades

Jogos, IA, web e vídeo

Manutenção

Versionada e automatizada

Filosofia

Performance-first

A maior parte da construção será realizada antes de abandonar o Windows: compilação, configuração, desenvolvimento, empacotamento, criação da ISO, instalação virtual e testes funcionais.

As únicas etapas que necessariamente dependerão do Gentoo físico serão a validação dos drivers nativos, o ajuste final do kernel, a compatibilidade real dos jogos e a otimização efetiva da CPU e GPU.

**O resultado não será apenas uma instalação personalizada do Gentoo, mas uma infraestrutura própria para construir, atualizar, testar e reinstalar seu sistema operacional continuamente.**