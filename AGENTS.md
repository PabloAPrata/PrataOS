# PrataOS Personal Performance

A trilha `personal-performance` foi integrada à `master` em `9d455e6`. Trabalhe em checkout/branch de desenvolvimento separado; não altere o checkout fixado do RUN ativo. Consulte o [diário do build atual](docs/workstation/build-2026-12-09-10.md) antes de retomar. Leia [ROADMAP.md](ROADMAP.md) para retomar pelo primeiro bloqueio concreto, [ARCHITECTURE.md](ARCHITECTURE.md) para distinguir a workstation e a receita, e [README.md](README.md) para parâmetros do build. Os testes de instalação e recuperação estão em [docs/workstation/qa.md](docs/workstation/qa.md).

A workstation Gentoo física é o ambiente preferido pelo operador. Ela roda a RC1 GNOME, com K0/Nouveau e dual boot Windows. Esta branch implementa a primeira candidata Personal Performance. Registre quais partes foram executadas e quais foram apenas inspecionadas ou simuladas. Preserve K0/K1/K2, o commit RC1 e o histórico da Builder/Plasma.

Use o snapshot Gentoo fixado, commit limpo e diretórios distintos por execução. Antes de substituir a referência instalada, siga o roteiro de backup e recuperação. Trate K0/NVIDIA, K3, userspace Zen 3 e experimentos como séries de medição separadas. Consulte o operador quando a escolha afetar particionamento, licenças ou o escopo de validação.

Alterações de ESP/NVRAM/UEFI, reinício físico, escrita em mídia externa ou disco, formatação e licenciamento seguem as autorizações específicas do plano. Chaves privadas, credenciais e inventários com identificadores ficam fora do Git. Preserve Windows, Jogos e a instalação Gentoo de referência durante build e QA. O operador planeja instalações limpas futuras com rEFInd, condicionadas a backup externo, validação e autorização concreta. [Plano](docs/workstation/dual-boot-refind.md).
