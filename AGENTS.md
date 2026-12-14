# PrataOS Personal Performance

Siga o roteiro oficial de construção e os critérios de homologação do roadmap. Use uma branch de desenvolvimento separada para preservar o checkout fixado de qualquer RUN ativo. Use o snapshot Gentoo fixado, um checkout limpo e diretórios distintos por execução. [Guia de construção](docs/construir-live.md) · [Roadmap](ROADMAP.md) · [Arquitetura](ARCHITECTURE.md)

Registre o que foi executado, inspecionado ou simulado. Preserve os artefatos K0/K1/K2, o commit RC1 e o histórico da Builder/Plasma. Em ensaios de desempenho, isole as mudanças de driver, kernel e userspace. [Protocolo de benchmarks](benchmarks/README.md)

Mantenha chaves privadas, credenciais e inventários com identificadores fora do Git. Preserve as instalações e os dados existentes durante o build e o QA. Cumpra as autorizações específicas para alterações de ESP/NVRAM/UEFI, reinício físico, gravação em mídias e discos, formatação e aceitação de licenças. Confirme o plano aprovado e o backup antes de substituir uma instalação física.
