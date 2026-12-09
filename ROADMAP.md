# Roadmap do PrataOS Personal Performance

## Objetivo

Gerar na workstation física uma ISO Gentoo GNOME instalável offline, preservar o dual boot Windows e medir separadamente as mudanças de driver, kernel e userspace. As prioridades do operador são jogos, IA local, navegação e renderização. O critério de conclusão é instalação recuperável e ganhos medidos com estabilidade.

A estação roda a RC1 GNOME instalada a partir de `PrataOS-GNOME-K0-test-r2.iso`. O Git base da trilha é a RC1 `38b88fa`; a receita física começou em `8eaa35a` e evoluiu com localidade e aplicativos. O candidato organizado por `make release` ainda não foi produzido. Nenhum ganho de desempenho foi atribuído a K3, NVIDIA ou userspace Zen 3.

## Próximos passos em ordem

| Etapa | Objetivo | Trabalho e critério de aceite |
| --- | --- | --- |
| 0 · Preservar a referência | Conseguir voltar ao Gentoo K0 e ao Windows | Confirmar hashes da ISO e arquivos K0/K1/K2 se mover os insumos. Fazer backup externo autorizado de Btrfs, Portage, K0, initramfs e ESP Gentoo. Validar restauração de `@`, `@home`, `@cache` e `@log` e o caminho de boot do Windows. |
| 1 · Preparar o build físico | Passar o preflight a partir de insumos autenticados | Na sessão Gentoo nativa, confirmar root/CAP_SYS_ADMIN e namespaces. Disponibilizar Stage 3 AMD64 systemd/glibc multilib com assinatura, keyring Gentoo, snapshot fixado, K0/K1/K2 e chave pública/agente de release. Disponibilizar Catalyst, squashfs-tools, pahole e cpuid2cpuflags. Verificar Btrfs e espaço. Registrar a escolha de licença NVIDIA separadamente se o candidato for incluir o driver. |
| 2 · Resolver e compilar | Produzir toolchain, userspace, binpkgs e kernel rastreáveis | Rodar `make preflight` e o fluxo por fase ou `make release`. Confirmar a resolução integral Portage em Stage 3, ABI32/64, versões de toolchain, replay offline e config/firmware K3. Revisar o bootstrap Rust se o resolvedor voltar a indicar ciclo. Passa com binpkgs e módulos correspondentes preservados, sem falhas de build. |
| 3 · Gerar a primeira candidata Personal Performance | Conseguir iniciar as duas novas mídias e comprovar a instalação offline | Verificar hashes/assinaturas e guardar a ISO RC1. Validar português do Brasil, cedilha, dicionário, Bluetooth, Firefox compilado, Decibels e demais pacotes. Testar boot, payload adulterado, origem protegida, cancelamento, instalação e recuperação em alvos descartáveis autorizados. Antes da primeira escrita física, confirmar plano de disco e preservação do Windows/Jogos. |
| 4 · Validar NVIDIA com controle | Isolar o efeito do driver | Medir K0/Nouveau e depois K0/NVIDIA no mesmo userspace em hardware físico. Confirmar K2/NVIDIA e testar Vulkan 32/64 bits, Wayland/XWayland, EGL, 144 Hz, VRR sob carga, áudio e periféricos. Se a rota K0/NVIDIA exigir revisão do empacotamento, conservar K0/Nouveau e resolver separadamente. |
| 5 · Medir K3 e Zen 3 | Identificar ganhos e regressões por mudança | Medir K3/EEVDF primeiro. Testar HZ=1000, preempção total e LAVD em ensaios independentes. Comparar userspace Zen 3 no mesmo kernel e driver. Preservar a rota K0 e registrar cold boots, estabilidade, FPS e frametime. Promover somente após os gates do protocolo. |
| 6 · Workloads físicos | Homologar produtividade, multimídia e jogos | Validar Steam/Proton por título quando autorizado, CUDA SM 12.0, PyTorch e llama.cpp com versões fixadas, Blender e FFmpeg acelerados. Reproduzir PipeWire/Keyring/TPM, validar áudio e Bluetooth e só aplicar correções coerentes com a evidência. Medir inibição e leases antes de projetar a autoridade privilegiada de tuning. |
| 7 · Promover release | Publicar um conjunto assinado e reproduzível | Rodar segundo build limpo e comparar manifestos e conteúdo lógico, anotar diferenças justificadas, reunir QA vinculado a `SHA256SUMS` e assinar o relatório. Rodar `make promote` somente após os gates. Manter o último conjunto verificado e o K0 recuperável. |

Os testes de desempenho e integração são feitos nesta workstation. Ensaios com formatação, mídia adulterada ou falha de energia precisam de um destino descartável autorizado. A infraestrutura de VM continua disponível como opção para esses ensaios, sujeita à escolha do operador. Use [QA e recuperação](docs/workstation/qa.md) e [protocolo de benchmarks](benchmarks/README.md).

## Retomada rápida para Claude, Codex ou OpenCode

1. Use a branch `personal-performance`. Confira `git status --short --branch` e leia [AGENTS.md](AGENTS.md), [ARCHITECTURE.md](ARCHITECTURE.md) e [README.md](README.md). O commit e a branch são a referência do contexto; revise o código antes de concluir que um alvo já foi executado.
2. A última coleta viu K0 6.18.65, Nouveau e 233 GiB livres na partição Gentoo. Na sessão de agente, root e namespaces estavam indisponíveis, e faltavam Catalyst, squashfs-tools, pahole e cpuid2cpuflags. Confira novamente em sessão nativa. Nenhuma autorização para instalar dependências no host, aceitar licenças, alterar firmware/ESP/NVRAM, formatar discos ou reiniciar fisicamente decorre de um commit ou push.
3. Os testes da receita já executados incluem checks Bash/Python, assinatura com rejeição de payload adulterado, resolução Portage da seleção de aplicativos, composição XKB/Compose, configuração GNOME/Bluetooth em staging e compilação isolada do Decibels com TypeScript 6. O ensaio completo do instalador e da ISO ainda não aconteceu nesta trilha.
4. Quando um insumo estiver ausente, registre o bloqueio concreto e o resultado do último comando. Preserve o checkout `master` e as receitas da Builder/RC1. A receita corrente é o `Makefile` desta branch e os scripts `build/personal-*.sh`.
