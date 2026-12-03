# Fase 03 — construcao dos pacotes

Em andamento desde 03/12/2026. A etapa 6 (aplicativos de jogos, IA, navegacao e produtividade) depende de confirmacao do usuario antes de qualquer instalacao ou configuracao.

A etapa 1 foi iniciada sobre o rootfs isolado da Fase 02. O comando do Portage compila binutils, GCC, glibc, LLVM e Rust, gera pacotes binarios e usa `MAKEOPTS=-j6` e `CARGO_BUILD_JOBS=4` para reduzir pressao de memoria. O rootfs usa `-O2 -pipe` generico: PKU, MWAIT, MWAITX e WBNOINVD habilitados pelo GCC para `znver3` nao constam das flags expostas pela VM. Um executavel minimo de teste nao comprova que toda a toolchain compilada para znver3 funcionara na VM.

O log em andamento esta na Builder em `/var/tmp/fase03-toolchain.log`; o processo e a VM devem permanecer ativos enquanto a construcao estiver em curso. A compilacao foi iniciada com alteracoes do projeto ainda nao commitadas. O commit da fase inicial e, portanto, apenas uma referencia parcial; nao afirmar reprodutibilidade exata dessa primeira execucao.

O overlay COSMIC foi obtido na revisao especificada em `manifests/cosmic-overlay.lock` e copiado ao rootfs, mas nao registrado como repositorio nem instalado. As configuracoes graficas e multimidia locais sao preliminares; so serao aplicadas depois da simulacao de dependencias. O pacote COSMIC sera instalado na etapa 5 apenas apos validar o overlay e as excecoes individuais de keywords.

## Progresso registrado

- Etapa 1 concluída: binutils 2.47, GCC 16.2.1, glibc 2.43, LLVM 23.1.6 e Rust 1.99.1 construídos no rootfs. Programas C mínimos de 32 e 64 bits e um programa Rust compilaram e executaram em chroot com `/proc`, `/sys` e `/dev` montados; `llvm-config` respondeu. Uma tentativa anterior sem `/proc` produziu erro de carregamento do rustc e não representa uma falha do compilador.
- Etapa 2 concluída: Coreutils, Bash e systemd construídos com a toolchain validada.
- Etapa 3 iniciada após simulação de dependências. Mesa requer LLVM 22; será instalado em paralelo com o LLVM 23. As exceções multilib propostas foram registradas por pacote. Log na Builder: `/var/tmp/fase03-graphics.log`.
- As flags continuam genéricas; nenhum pacote desta execução deve ser descrito como compilado para znver3.

O commit de origem do snapshot Gentoo foi posteriormente identificado no arquivo autenticado `metadata/timestamp.commit`: `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`. Os scripts ainda precisam ser aprimorados para reconstruir e verificar automaticamente essa revisão específica.
