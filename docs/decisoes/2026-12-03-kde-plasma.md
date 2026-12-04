# Decisão: KDE Plasma como desktop principal

Data: 03/12/2026. Decisão tomada pelo usuário após comparação entre KDE Plasma e COSMIC.

O projeto passa a usar KDE Plasma em Wayland como ambiente principal. A escolha prioriza a disponibilidade de pacotes estáveis no repositório principal do Gentoo, a manutenção e a personalização para uma experiência inspirada no macOS. Aplicações próprias poderão continuar sendo desenvolvidas em Rust; sua integração visual será escolhida de acordo com o KDE. Não há conclusão de superioridade de FPS ou latência sem testes no hardware físico.

A política é selecionar a versão mais recente marcada `amd64` estável no snapshot Gentoo fixado em cada build, registrando esse snapshot e as versões; atualizar o snapshot exige decisão explícita. No snapshot `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`, `kde-plasma/plasma-meta` 6.7.6 está marcado estável e 6.8.4 está marcado `~amd64`. Isso registra a situação desse snapshot, não uma garantia sobre versões futuras ou o restante da resolução de dependências.

## Estado da migração

A compilação do COSMIC foi interrompida voluntariamente quando a escolha foi reavaliada: quatro de 210 pacotes haviam sido concluídos e o ambiente completo não foi instalado. A configuração ativa do overlay e as exceções do COSMIC foram arquivadas na Builder em `/var/lib/gentoo-performance/archive/cosmic-pre-kde`; a cópia do overlay e os pacotes parciais ainda permanecem no rootfs e serão avaliados antes da entrega da imagem. Não afirmar que o sistema já usa KDE ou que o rootfs está limpo. Os pacotes genéricos de toolchain, base, gráficos e multimídia continuam aproveitáveis.

A etapa 6 da Fase 03, sobre aplicações de jogos, IA, navegação e produtividade, continua condicionada à confirmação do usuário. Benchmarks, testes de estabilidade e confirmação de backup verificável permanecem dispensados por decisão anterior do usuário.
