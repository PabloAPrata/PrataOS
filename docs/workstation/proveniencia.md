# Proveniência da workstation

| Item | Evidência |
| --- | --- |
| Origem Git | `personal-performance` partiu de `6f27925` em `origin/gnome-calamares`, incorporou o RC1 `38b88fa` e registrou o primeiro candidato de receita em `8eaa35a`. Consulte os commits seguintes para configuração e aplicativos. |
| ISO de referência | `PrataOS-GNOME-K0-test-r2.iso`, 7.322.521.600 bytes, SHA-256 `d10354a04833518671fa4f6102225133b66644e21bcb920853f58cc49f69cb0d`. O operador confirmou que a usou para instalar o Gentoo físico em funcionamento. |
| Composição da ISO de referência | Estrutura GRUB BIOS/UEFI, K0, GNOME Live, Calamares 3.4.2-r1 e payload SquashFS interno inspecionados. O payload contém K0, fstab vazio e machine-id vazio. A nova receita conserva o payload aninhado e acrescenta verificação de assinatura e conteúdo antes da escrita. |
| Kernels e NVIDIA históricos | Os arquivos K0/K1/K2 e o bundle NVIDIA 595.112.07 passaram na conferência dos manifestos do Git. O build Personal Performance usa K0 a partir do arquivo verificado, K2 como controle de configuração e prepara K3. |
| Decibels | Fonte oficial 49.6.1 conferida com BLAKE2B e SHA-512 do Manifest GURU. Compilação isolada com TypeScript 6.0.3, verificação de desktop/AppStream e catálogo pt-BR em staging passaram. |
| Builder anterior | Os scripts de composição e logs em `/var/lib/gentoo-performance/gnome-g05.xCA9tCwP/` dependem de recuperar o endereço e verificar a identidade SSH da Builder. Esse caminho não estava acessível localmente. ArtCraft e a configuração Flathub da RC1 permanecem na trilha histórica. |
| Testes da receita nova | Foram executadas verificações estáticas, testes unitários, assinatura de teste com rejeição de payload adulterado, simulações Portage e verificações de locale, XKB/Compose e `bluetooth.service` em staging. Ainda falta produzir uma ISO desta branch e passar pelos testes integrados. |

O RUN `7e17b46db77f.4xAiVe7Q` foi iniciado em 09/12/2026 com commit `7e17b46db77ffad6854d11322a8a1330508d5e79`. O [diário](build-2026-12-09-10.md) registra evidências de target e Live concluídos, desvios da receita e gates pendentes. Binários oficiais das mídias exigem inventário próprio de origem, build IDs, assinaturas e hashes; a evidência exportada ainda não inclui um manifesto completo desses binários.

Na workstation observada, o volume Jogos estava disponível para leitura. A ISO de referência estava no subdiretório `PrataOS-ISO` e os arquivos de kernel e NVIDIA, em `Code/Projetos/PrataOS/artifacts`. Recupere-os por hash e confira a montagem atual. Reserve o destino Btrfs dedicado para a saída.

[Manifesto K0/K1/K2](../../manifests/fase-04-kernels-sha256.txt) · [Manifesto NVIDIA K2](../../manifests/fase-05-nvidia-k2-sha256.txt) · [Snapshot Gentoo](../../manifests/gentoo-repository.lock)
