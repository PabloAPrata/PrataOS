# Contexto de transferência — Gentoo Performance Workstation

Atualizado em 03/12/2026, aproximadamente 23:47 (America/Sao_Paulo). Este arquivo é uma fotografia para retomar o trabalho: confirme processos, rede, arquivos e versões antes de agir. Não contém chaves privadas, senhas ou tokens. O `AGENTS.md` na raiz é a especificação vigente; não o substitua por versões antigas. Leia também `docs/fase-03.md` e `docs/decisoes/2026-12-03-kde-plasma.md`.

## Objetivo e instruções do usuário

Construir no Windows uma infraestrutura para uma ISO Gentoo personalizada pré-compilada, com instalador e recuperação, visando Ryzen 7 5700X, RTX 5060 Ti 16 GB, 32 GB RAM e SSD Fanxiang S660. Ambiente alvo: Gentoo AMD64 systemd, glibc/multilib, KDE Plasma estável, Wayland/XWayland, PipeWire/WirePlumber, NVIDIA, Btrfs e systemd-boot. Usar Builder VM para compilar e Testing VM independente para validar; não clonar a VM como imagem de produção e não instalar fisicamente ainda.

O usuário pediu: faça autonomamente o que puder e explique claramente quando precisar de ação dele. Na Fase 00, ele autorizou pular benchmarks, testes de estabilidade e confirmação de backup verificável; eles **não foram executados nem aprovados**. Não tratar essa exceção como aprovação para destruir dados ou formatar disco físico. Na Fase 03, autorizou as etapas 1 a 5 e pediu expressamente: **antes de começar a etapa 6 — aplicações de jogos, IA, navegação e produtividade — parar e confirmar com ele o que será instalado ou configurado**. Isso continua valendo mesmo que o AGENTS descreva pacotes candidatos. Não instalar nem configurar a integração de navegador antes dessa confirmação. Não reiniciar a partir da seção “Primeira etapa prática” do AGENTS: há trabalho concluído documentado abaixo.

Em 03/12/2026, usuário substituiu COSMIC por KDE Plasma mais recente estável para AMD64 no snapshot Gentoo fixado. Escolha documentada em `docs/decisoes/2026-12-03-kde-plasma.md`. Não atualizar snapshot automaticamente: o AGENTS exige decisão explícita registrada no manifesto. A sessão principal será Wayland, com XWayland. O arquivo atual `AGENTS.md` foi enxugado pelo usuário e estava modificado no Git; preservar sua edição.

## Localização, ferramentas e acesso

- Projeto: `D:\Code\Projetos\Prata` (Windows/PowerShell). Git inicializado; não presumir árvore limpa.
- VMware: `C:\Program Files\VMware\VMware Workstation\vmrun.exe`.
- Builder: `D:\Code\Projetos\Prata\artifacts\vms\gentoo-builder\gentoo-builder.vmx` (UEFI, 12 vCPUs, 22 GiB, disco expansível de 300 GiB).
- Testing: `D:\Code\Projetos\Prata\artifacts\vms\gentoo-testing\gentoo-testing.vmx` (UEFI, 8 vCPUs, 12 GiB, disco 100 GiB). Não executar ambas simultaneamente com essas alocações.
- Builder instalada: hostname `gentoo-builder`, último IP `192.168.190.129` por DHCP VMware; pode mudar. Ela é acessível via SSH root com chave, não por senha. Identidade e known_hosts estão no diretório local ignorado `artifacts/vms/gentoo-builder/`; nunca imprimir, copiar para o repositório ou embutir a chave privada na imagem.
- Rootfs de construção dentro da Builder: `/var/lib/gentoo-performance/rootfs/zen3`. Apesar do nome, **a compilação atual é genérica**, não otimizada para Zen 3.
- Fontes e caches dentro do rootfs: `/var/db/repos/gentoo`, `/var/cache/binpkgs`, `/var/cache/distfiles`; no host Builder acrescente o prefixo do rootfs. Log da compilação atual: `/var/tmp/fase03-kde.log` na Builder.
- O Windows usa `D:` no Fanxiang e `C:` no Kingston, conforme inventário. Dados de espaço são variáveis; consultar novamente. Na última consulta a Builder tinha cerca de 281 GiB livres em seu filesystem de 299 GiB.

Exemplos de **consulta**, executados na raiz do projeto no PowerShell:

```powershell
& 'C:\Program Files\VMware\VMware Workstation\vmrun.exe' list
$builderKey = 'D:\Code\Projetos\Prata\artifacts\vms\gentoo-builder\builder-access'
$builderKnownHosts = 'D:\Code\Projetos\Prata\artifacts\vms\gentoo-builder\installed_known_hosts'
ssh.exe -i $builderKey -o BatchMode=yes -o "UserKnownHostsFile=$builderKnownHosts" root@192.168.190.129 'hostname; date -Is; tail -30 /var/tmp/fase03-kde.log'
ssh.exe -i $builderKey -o BatchMode=yes -o "UserKnownHostsFile=$builderKnownHosts" root@192.168.190.129 'ps -eo pid,args | grep "[e]merge.*plasma-meta"'
git status --short
git log -5 --oneline
```

IP, horário, nomes de processos e contadores mudam. Se SSH falhar, verifique VM e IP antes de tomar medidas; não desabilite a verificação de host key. A VM já foi suspensa uma vez: depois de retomá-la, confirme o relógio e a sincronização antes de baixar/validar artefatos. Não desligar nem suspender durante build em andamento. Snapshots VMware existentes: `builder-base-2026-12-03` e `builder-portage-boot-2026-12-03`; não reverter sem avaliar perda do trabalho posterior.

## Estado da Fase 00 a 02

- A Fase 00 teve inventário Windows e relatório HWiNFO em `C:\Program Files\HWiNFO64\XBOX.HTM`. Exceções do usuário acima; informações detalhadas em `docs/fase-00-inventario.md`, que contém entradas cronológicas antigas também.
- Builder Gentoo instalado em seu disco virtual com perfil systemd/multilib, systemd-boot e rede/SSH funcionais; Testing independente criada. A Builder possui kernel binário Gentoo inicial; detalhes e limitação da atualização de kernel em `docs/builder-portage-boot.md`.
- Rootfs separado criado de Stage 3 oficial systemd/multilib verificado. Locale pt_BR.UTF-8, America/Sao_Paulo, NetworkManager, Polkit, resolved, nftables, journald. `systemd-networkd` foi mascarado no rootfs para evitar conflito com NetworkManager. Rootfs não deve conter credenciais nem identificadores da Builder.
- Cópia separada do rootfs foi iniciada via UEFI na Testing, com kernel/initramfs genéricos emprestados da Builder e ajustes temporários apenas na cópia (UUIDs, SSH, firewall, DNS). Btrfs, NetworkManager, resolved, firewall e DNS foram verificados. Não é ISO nem validação NVIDIA física. Consulte `docs/fase-02-sistema-raiz.md` e `manifests/fase-02.txt`.

## CPU e reprodutibilidade: limitação importante

A VM reportou AVX2, FMA, BMI1 e BMI2, mas não expôs `pku`, `monitor`, `monitorx` e `wbnoinvd`, relevantes para código habilitado por `-march=znver3`. Testes pequenos com essa opção passaram, mas não validam toda a toolchain. Portanto, o rootfs atualmente usa `COMMON_FLAGS="-O2 -pipe"` e um subconjunto `CPU_FLAGS_X86` observado na VM; `config/portage/make.zen3.conf` é proposta não aplicada. `build/check-cpu-target.sh` e a guarda em `build/build-packages.sh` devem ser respeitados. Não alegar binários Zen 3 otimizados nem forçar o perfil até solucionar e verificar a exposição das instruções; confirmar `cpuid2cpuflags` no hardware físico futuramente.

O snapshot Gentoo autenticado registrou commit `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c` em `manifests/gentoo-repository.lock`; Plasma 6.7.6 estava marcado `amd64` estável nesse snapshot e 6.8.4 era `~amd64`. O estado de uma versão num snapshot não comprova que todos os recursos tenham sido testados. O build inicial da toolchain começou com alterações não commitadas; não alegar reconstrução exata ou byte a byte. Registrar commit real, configuração, versões, lista completa e hashes nas próximas builds.

## Fase 03 — estado detalhado

1. **Toolchain concluída:** binutils 2.47, GCC 16.2.1, glibc 2.43, LLVM 23.1.6, Rust 1.99.1; binpkgs gerados. Compilação e execução em chroot de C 32/64 bits e Rust passaram; `llvm-config` respondeu. O `rustc` pode falhar fora de chroot com `/proc` não montado por resolução do carregador; não confundir isso com falha comprovada do compilador. `tests/rootfs/check-toolchain.sh`, `manifests/fase-03-toolchain-sha256.txt`, log `/var/tmp/fase03-toolchain.log`.
2. **Base concluída:** systemd, Coreutils e Bash reconstruídos; log `/var/tmp/fase03-base.log`.
3. **Gráficos concluídos:** Mesa 26.2.7, DRM, Wayland, Vulkan loader e XWayland; LLVM 22.1.8 foi instalado em paralelo ao LLVM 23. Verificações Vulkan 32/64 via llvmpipe funcionaram em software; **não comprovam NVIDIA física**. Código em `tests/rootfs/vulkan-smoke.c`, script `tests/rootfs/check-vulkan.sh`, hashes `manifests/fase-03-graficos-sha256.txt`, log `/var/tmp/fase03-graphics.log`.
4. **Multimídia compilada:** PipeWire 1.6.9, WirePlumber e FFmpeg; unidades globais de usuário para PipeWire/WirePlumber habilitadas. Áudio real ainda não foi testado. Configuração em `config/portage/package.use/multimedia`, log `/var/tmp/fase03-multimedia.log`.
5. **Plasma em andamento:** simulação passou para 333 pacotes; na consulta das 23:47 de 03/12/2026 havia 125 concluídos e o pacote 126 estava em construção. O número envelhece rapidamente: verifique log e processo. `kde-plasma/plasma-meta` 6.7.6 usa configuração em `config/portage/package.use/kde`; `-browser-integration` foi escolhido para respeitar a parada da etapa 6. Não afirmar que o desktop já está instalado ou validado, nem assumir que a compilação não falhou ao final.
6. **Bloqueada por escolha do usuário:** ao concluir e verificar a etapa 5, apresentar uma proposta concreta e pedir confirmação do que instalar/configurar em jogos, IA, navegação e produtividade. Não prosseguir até a resposta.

COSMIC: a compilação anterior foi interrompida com quatro pacotes concluídos. Configuração ativa de overlay, keywords e package.env foi arquivada na Builder em `/var/lib/gentoo-performance/archive/cosmic-pre-kde`; a cópia do overlay e pacotes parciais ainda existem no rootfs e devem ser avaliados antes de entregar uma imagem. Não reativar automaticamente nem remover cegamente dependências compartilhadas. Arquivos COSMIC ainda existem no repositório para registro. **`packages/fase-03-grupos.txt` está obsoleto e ainda lista `cosmic-base/cosmic-meta`; não usá-lo como fonte para instalar desktop.** A fonte executável atual `build/build-packages.sh` seleciona `kde-plasma/plasma-meta`.

## Como acompanhar e retomar com segurança

O processo já ativo executa dentro do rootfs algo equivalente a:

```bash
emerge --oneshot --buildpkg --quiet-build=y --update --newuse --backtrack=100 kde-plasma/plasma-meta
```

A execução é orquestrada por `build/build-packages.sh --build desktop`, com `MAKEOPTS=-j6` e `CARGO_BUILD_JOBS=4`. Seu script monta `/proc`, `/sys` e `/dev` no rootfs e prepara `resolv.conf`, restaurando-os no encerramento normal. Enquanto o processo estiver ativo, essas montagens são esperadas: **não desmontá-las, iniciar outro emerge, nem modificar configurações Portage concorrentes**. Primeiro confira processo, log, espaço, causa de falhas e locks. Ao término verifique limpeza de montagens e `resolv.conf`; se houver interrupção anormal, diagnostique cuidadosamente antes de recuperar. Não matar o processo só porque o log demora; builds de Qt/KDE podem levar tempo.

O script pertence ao Windows, mas deve executar como root **dentro da Builder**, com hostname `gentoo-builder`, e preservando LF. Exemplo para simular somente depois de terminar a execução existente, a partir da raiz em PowerShell, sem depender de pasta compartilhada NTFS para compilar:

```powershell
$builderKey = 'D:\Code\Projetos\Prata\artifacts\vms\gentoo-builder\builder-access'
$builderKnownHosts = 'D:\Code\Projetos\Prata\artifacts\vms\gentoo-builder\installed_known_hosts'
# Usar o conteúdo de build/build-packages.sh com finais LF, enviado via stdin SSH.
# No destino, o comando equivalente é: bash -s -- --pretend desktop
```

Forma reproduzível usada anteriormente no Windows, via Python (altere `--pretend` para `--build` somente quando apropriado):

```python
from pathlib import Path
import subprocess
script = Path('build/build-packages.sh').read_bytes().replace(b'\r\n', b'\n')
ssh = [
    'ssh.exe', '-i', r'D:\Code\Projetos\Prata\artifacts\vms\gentoo-builder\builder-access',
    '-o', 'BatchMode=yes', '-o', 'ServerAliveInterval=20',
    '-o', r'UserKnownHostsFile=D:\Code\Projetos\Prata\artifacts\vms\gentoo-builder\installed_known_hosts',
    'root@192.168.190.129', 'bash -s -- --pretend desktop',
]
subprocess.run(ssh, input=script, check=True)
```

Esse script tem opções `--pretend`/`--build` e grupos `toolchain`, `base`, `graphics`, `multimedia`, `desktop`. Não implementa etapa 6. `--build` altera o rootfs e gera binpkgs; antes dele examine plano e estado. O log `/var/tmp/fase03-kde-plan.log` registra a simulação atual. A chamada anterior redirecionou o build para `/var/tmp/fase03-kde.log`. O trabalho atual iniciou em sessão SSH; não presumir que sobreviverá a todas as desconexões. Se falhar, verifique o log e o estado real do Portage antes de decidir retomar.

## Pendências após o término do Plasma

- Verificar êxito efetivo no log/estado Portage e binpkgs, preservar logs e hashes, registrar versões, USE flags, commit do snapshot e os arquivos usados. As fontes iniciaram de uma árvore com alterações não commitadas: registrar isso honestamente.
- Verificar configurações de sessão e SDDM de maneira compatível com systemd e rootfs; assegurar que serviços/usuários não carreguem dados próprios da Builder. Validar no ambiente adequado, sem afirmar que o desktop gráfico, áudio ou GPU física funcionam sem teste. A validação em VM independente e o kernel virtual são etapas próprias posteriores; não alegar que existe ISO.
- Investigar e resolver de forma versionada a cópia/pacotes residuais COSMIC e a lista `packages/fase-03-grupos.txt` obsoleta. Não apagar arquivos do usuário nem misturar dados/UUIDs/chaves da Builder na imagem.
- Reavaliar `@world`, dependências e necessidades das flags; não executar `--emptytree` indiscriminadamente. Avaliar emissão de manifesto abrangente e hashes para os novos binpkgs. Garantir que a configuração aplicada possa ser reproduzida a partir do Git; parte do estado ainda não está versionada.
- Parar antes de instalar/configurar jogos, IA, navegação ou produtividade e pedir confirmação ao usuário. Depois da etapa 6, prosseguir para as demais fases conforme ele autorizar; ISO, instalador, kernels personalizados e validação NVIDIA física permanecem futuros.

## Estado Git observado na transferência

HEAD observado: `5ee0551 Adota KDE Plasma estavel como desktop`; anteriores `ced5a84`, `aebec01`, `0600d10`, `b7a2db2`. Havia alterações não commitadas em `AGENTS.md` (reescrita do usuário), `config/portage/make.conf`, `make.zen3.conf`, `package.env`, `package.use/multimedia`, `manifests/cosmic-overlay.lock`; novos arquivos relacionados ao COSMIC, manifesto de gráficos e testes Vulkan também não estavam rastreados. **Não descartar, sobrescrever, resetar ou commitar indiscriminadamente essas alterações**. A situação pode ter mudado; execute `git status --short`.

Arquivos de interesse: `docs/fase-03.md`, `docs/fase-02-sistema-raiz.md`, `docs/fase-00-inventario.md`, `docs/builder-portage-boot.md`, `docs/decisoes/2026-12-03-kde-plasma.md`, `manifests/gentoo-repository.lock`, `build/build-packages.sh`, `build/check-cpu-target.sh`, `config/portage/package.use/{graphics,multimedia,kde}`. Alguns documentos são registros cronológicos e contêm afirmações superadas; priorizar registros mais recentes e conferir a máquina.

## Primeira mensagem sugerida ao OpenCode

> Leia `AGENTS.md` e `docs/CONTEXTO-OPENCODE.md`, confira `git status` e o estado da Builder e do processo de compilação do Plasma antes de modificar qualquer coisa. Continue a Fase 03 a partir do estado real, sem reiniciar fases já feitas. Ao chegar à etapa 6, pare e confirme comigo quais aplicações de jogos, IA, navegação e produtividade serão instaladas ou configuradas. Preserve as exceções de benchmarks, estabilidade e backup que já autorizei.
