# PrataOS Personal Performance

Gentoo AMD64 multilib para a workstation Ryzen 7 5700X e RTX 5060 Ti. A receita usa o GNOME Minimal da linha `gnome-calamares` e recompila em árvores isoladas no próprio Gentoo. A Live usa K0 e Calamares. O destino recebe K0 e K3, Btrfs e GRUB em ESP dedicada.

`make check` roda os testes locais sem formatar discos. `make inventory OUT=/caminho/novo` registra a coleta em um diretório privado. O inventário inclui identificadores de dispositivos e deve ficar fora do Git.

## Build físico

Execute em sessão Gentoo nativa com um checkout limpo do commit a construir. O diretório de trabalho deve ser Btrfs, pertencer a root e ter modo 0700. Reserve pelo menos 180 GiB livres para iniciar, incluindo 40 GiB de margem. Os logs e insumos ficam em `BUILD_ROOT/runs/<RUN>`.

| Variável | Insumo |
| --- | --- |
| `COMMIT` | SHA completo do checkout |
| `BUILD_ROOT` | Diretório Linux dedicado ao build |
| `STAGE3` e `GENTOO_KEYRING` | Stage 3 AMD64 systemd/glibc multilib oficial, seu arquivo adjacente `.asc` e keyring público Gentoo |
| `GENTOO_REPO` | Árvore Gentoo autenticada previamente, no commit oficial do lock do projeto |
| `KERNEL_ARCHIVES` | Diretório com os três arquivos K0/K1/K2 publicados |
| `RELEASE_KEY`, `RELEASE_KEYRING`, `RELEASE_GNUPGHOME` | Fingerprint e chave pública única para verificar a release, mais diretório externo de assinatura |
| `NVIDIA_LICENSE` | `none` por padrão. Use `private` somente após autorização de instalação local e inclusão na mídia privada |
| `K3_EXPERIMENT` | `baseline` por padrão. `hz1000`, `preempt` e `generic` geram variantes de ensaio |

Instale no host as ferramentas indicadas pelo preflight, incluindo Catalyst, squashfs-tools, pahole e GRUB com BIOS/UEFI. O ambiente que executa o build precisa do namespace de montagem e de acesso ao agente de assinatura.

```bash
make preflight
make release
```

`make release` inicia uma execução nova e roda preflight, rootfs, packages, kernel, Stage 4, ISO e verificações estáticas. Para inspecionar saída entre fases, inicie com `make preflight`, guarde o valor de `RUN` e execute `make rootfs packages kernel stage4 iso test RUN=<RUN>` sem paralelismo. `make release RUN=<RUN>` continua uma execução que já passou pelo preflight. O build conserva logs de falhas e insumos usados. Cada release candidata inclui Stage 4, índice e binpkgs, K3, mídia Live, mídia de recuperação, hashes e assinatura. `make promote` exige `QA_REPORT` e sua assinatura vinculadas ao candidato. Siga o roteiro de homologação antes de promover ou levar a mídia ao computador físico. [QA e recuperação](docs/workstation/qa.md)

## Estado

A ISO GNOME que serviu de referência, as receitas Builder da RC1 e o histórico Plasma permanecem disponíveis em suas trilhas. A receita física precisa de validação integral em Gentoo nativo e QA em VM. O roteiro registra as etapas físicas ainda pendentes. [Proveniência e progresso](docs/workstation/proveniencia.md) · [Benchmarks](benchmarks/README.md)
