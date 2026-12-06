# Fase 02 — sistema raiz

Concluída para a base genérica de validação em 03/12/2026. O rootfs vive em `/var/lib/gentoo-performance/rootfs/zen3` na Builder; o nome indica seu destino planejado, e os pacotes atuais são genéricos. A Fase 03 deverá produzir e comprovar os binários otimizados para Zen 3.

## Construção e configuração

- Stage 3 oficial AMD64 systemd/multilib, assinatura verificada; snapshot Gentoo autenticado por `emerge-webrsync`, copiado para o rootfs. A data do snapshot está registrada; ainda não há commit oficial Gentoo fixado.
- Portage configurado com otimização conservadora `-O2 -pipe`, pacotes binários locais, USE flags específicas e CPU_FLAGS_X86 obtidas por `cpuid2cpuflags` na VM. A lista é um subconjunto observado no ambiente virtual e deverá ser revista no hardware físico.
- Locale pt_BR.UTF-8, fuso America/Sao_Paulo, NetworkManager com Polkit, resolved, nftables e limites persistentes de journald. O rootfs não contém senha de usuário, chave SSH autorizada da Builder, machine-id ou UUID de instalação.
- O firewall do alvo bloqueia entradas não solicitadas. A instalação física deverá criar usuário, senha e regras necessárias aos aplicativos ou jogos.

## Validação

Uma cópia independente do rootfs foi instalada no disco virtual de 100 GiB da VM Testing. Para esta validação foram acrescentados somente na cópia um kernel e initramfs genéricos da Builder, UUIDs, chave SSH temporária, regra de SSH e DNS para a rede VMware. A cópia inicializou via UEFI e systemd; Btrfs, NetworkManager, resolved, firewall e SSH de teste ficaram ativos; a resolução de DNS funcionou. A consulta de dependências `emerge --pretend --update --deep --newuse @world` concluiu sem erro. Havia atualizações e recompilações propostas, não executadas indiscriminadamente.

O primeiro teste revelou systemd-networkd ativo junto ao NetworkManager por presets do Stage 3. As unidades do networkd foram mascaradas, e um segundo boot confirmou NetworkManager ativo, networkd mascarado e nenhum serviço em falha. A mesma correção foi aplicada ao rootfs de origem. Uma compilação mínima em 32 e 64 bits com `-march=znver3` executou com sucesso, mas não cobre todas as instruções dessa arquitetura.

## Limites para as próximas fases

O GCC habilita, com `-march=znver3`, instruções como PKU, MWAITX e WBNOINVD que não aparecem nas flags expostas à Builder. Não iniciar builds Zen 3 completos na VM até verificar a exposição de todas as instruções relevantes ou definir e testar uma alternativa. `config/portage/make.zen3.conf` é proposta não aplicada, não evidência de compatibilidade. O kernel usado no teste foi emprestado da Builder; kernels próprios, recuperação e gerenciamento de atualizações do kernel pertencem à Fase 04. O teste não é uma ISO nem uma validação do hardware NVIDIA físico.

As fontes e configuração estão neste repositório. O manifesto inicial registra que o projeto ainda não tinha commit no momento do bootstrap; commits oficiais do Gentoo, manifests completos de pacotes e reconstrução automatizada continuam pendentes. Os snapshots VMware são pontos de recuperação locais.
