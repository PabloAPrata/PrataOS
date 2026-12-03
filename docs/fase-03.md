# Fase 03 — construcao dos pacotes

Em andamento desde 03/12/2026. A etapa 6 (aplicativos de jogos, IA, navegacao e produtividade) depende de confirmacao do usuario antes de qualquer instalacao ou configuracao.

A etapa 1 foi iniciada sobre o rootfs isolado da Fase 02. O comando do Portage compila binutils, GCC, glibc, LLVM e Rust, gera pacotes binarios e usa `MAKEOPTS=-j6` e `CARGO_BUILD_JOBS=4` para reduzir pressao de memoria. O rootfs usa `-O2 -pipe` generico: PKU, MWAIT, MWAITX e WBNOINVD habilitados pelo GCC para `znver3` nao constam das flags expostas pela VM. Um executavel minimo de teste nao comprova que toda a toolchain compilada para znver3 funcionara na VM.

O log em andamento esta na Builder em `/var/tmp/fase03-toolchain.log`; o processo e a VM devem permanecer ativos enquanto a construcao estiver em curso. A compilacao foi iniciada com alteracoes do projeto ainda nao commitadas. O commit da fase inicial e, portanto, apenas uma referencia parcial; nao afirmar reprodutibilidade exata dessa primeira execucao.

O overlay COSMIC foi obtido na revisao especificada em `manifests/cosmic-overlay.lock` e copiado ao rootfs, mas nao registrado como repositorio nem instalado. As configuracoes graficas e multimidia locais sao preliminares; so serao aplicadas depois da simulacao de dependencias. O pacote COSMIC sera instalado na etapa 5 apenas apos validar o overlay e as excecoes individuais de keywords.
