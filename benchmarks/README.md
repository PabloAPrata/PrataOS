# Protocolo Personal Performance

Use este protocolo quando for comparar variantes de desempenho. Os testes de instalação estão na seção de homologação do guia. [Homologação](../docs/construir-live.md#homologação)

Crie um diretório externo por execução com inventário, manifesto, comando, hash e condições. Registre BIOS, microcódigo, kernels/config, módulos, Portage, apps, serviços, energia, temperaturas, resolução, taxa de atualização, compositor, VRR, limite de FPS e shader cache. Guarde CSV bruto do MangoHud e logs. Registre o motivo de métrica indisponível.

1. Compare K0/Nouveau e K0/NVIDIA com o mesmo userspace; use K2/NVIDIA como controle quando comparável.
2. Compare K3 EEVDF com K3/LAVD em ensaio separado. Habilite componentes do Gaming Mode um por vez. O modo atual aceita `prata-game run -- comando`; uso Steam opt-in com `prata-game run -- %command%`. `enable` adquire lease manual e `disable` encerra a manual e bloqueia novas ativações no boot corrente. Games abertos conservam suas leases. Habilite Feral por comando com `PRATA_GAME_FERAL=1` depois de `gamemoded -t`. A inibição opt-in é configurada com `PRATA_GAME_INHIBIT=1` no ambiente do serviço de usuário.
3. Compare o userspace Zen 3 no mesmo kernel e driver. Isole PGO/LTO, armazenamento, firmware e memória. Em Btrfs, use `fio` em um arquivo autorizado, com tamanho definido. Compare ZRAM 8 GiB LZ4/Zstd, PSI, swap, latência e OOM. Controle inicial NVMe `none`, compressão `zstd:1` e discard assíncrono.
4. Faça aquecimento e cinco pares A/B alternados por cenário. Separe shaders frios e quentes. Fixe cenas e versões de um jogo Vulkan, um DX11/Proton e um DX12/Proton. Faça cinco cold boots e cinco carregamentos por configuração de boot.
5. Registre média, 1%/0,1% lows, P95/P99/P99.9, dispersão, eventos acima de 50 ms e de duas vezes a mediana móvel. Use `perf sched` ou `rtla`, `systemd-analyze`, `fio`, métricas GPU, `llama-bench`, Blender e codificação. Guarde eventos RAS, Xid e MCE.

Para triagem quantitativa por cenário, `python3 benchmarks/compare.py medidos.csv --noise-percent N` consome `pair,a_p99_ms,b_p99_ms,a_throughput,b_throughput,a_boot_s,b_boot_s`. Campos opcionais indisponíveis permanecem vazios com justificativa nos logs. Analise todas as cargas prioritárias.

A adoção de uma variante de desempenho exige pelo menos 3% de melhora acima do ruído na métrica-alvo e direção consistente em quatro dos cinco pares. Investigue regressões acima de 2% em P99 ou 3% em throughput ou tempo de boot. A estabilidade exige uma hora de carga mista e duas horas de jogo sem novas falhas. Para o Gaming Mode, ensaie saída do launcher, dois jogos, SIGKILL, reboot e recursos indisponíveis. A política EPP permanece na baseline até uma candidata ser medida.
