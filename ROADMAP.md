# Workstation física

| Fase | Implementação disponível | Aceite pendente |
| --- | --- | --- |
| 0 · Proveniência | Worktree GNOME RC1, hash da ISO e bundles conferidos, configuração Live e payload estudados, inventário e roteiro de recuperação | Recuperar receita Builder e executar restauração em destino autorizado |
| 1 · Base GNOME | Coleta local de firmware, topologia, logs e estado dos serviços | Reproduzir falhas e validar áudio, Bluetooth, TPM e Keyring antes de alterar pacotes |
| 2 · NVIDIA | Perfil privado de userspace OpenGL/Vulkan ABI32, módulos K3 open e política de licenças | Homologar K0/NVIDIA, K2/NVIDIA, Wayland, vídeo, 144 Hz e jogos |
| 3 · K3 | Fragmento inicial K2→K3, matriz e diffs, Kbuild com Zen 3, ensaios HZ e preempção, staging de systemd-boot | Compilar na fonte exata, revisar símbolos e testar boot e recuperação |
| 4 · Userspace | Chroot isolado, Portage GPKG, toolchain smoke e replay sem rede | Compilação completa e comparação A/B |
| 5 · Tuning | Scopes e leases de Gaming Mode, inibição opt-in, protocolo de benchmarks | EPP privilegiado e demais ajustes condicionados a dados de frametime e recuperação |
| 6 · Compute | Roteiro para CUDA, renderização, navegador e firmware | Homologação em Blackwell com licença própria e versões fixadas |
| 7 · Mídia | Receita Stage 4/Live/recuperação, payload assinado, proteção de destino e gates de promoção | Build limpo, testes Calamares, QA dual boot e homologação física |
