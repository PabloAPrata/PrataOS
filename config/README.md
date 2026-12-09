# Configurações do PrataOS Personal Performance

A receita física está em [ARCHITECTURE.md](../ARCHITECTURE.md) e os próximos passos em [ROADMAP.md](../ROADMAP.md). O build aplica os arquivos aos rootfs de staging conforme [personal-rootfs.sh](../build/personal-rootfs.sh), [build-stage4.sh](../build/build-stage4.sh) e [build-media.sh](../build/build-media.sh).

| Diretório | Configuração ativa na receita física |
| --- | --- |
| `portage/` | Flags genéricas para Live/Recovery e Zen 3 para target/replay. USE/ABI32, exceções de toolchain e keywords precisas para Loupe, Bitwarden e Decibels. |
| `kernel/` | Fragmento K3 `personal.config` e variantes independentes `personal-hz1000.config` e `personal-preempt.config`. Os fragmentos comuns e de K1/K2 também servem à trilha histórica. |
| `locale/` e `keyboard/` | `pt_BR.UTF-8`, preferência ortográfica Mozilla, XKB `us+intl` e Compose da cedilha. |
| `desktop/` | Perfil plano do mouse como padrão GNOME, com ajuste pelo usuário. |
| `calamares/` | Sequência offline, idioma e teclado editáveis, partições, identidade, checagem de assinatura e geração de boot. |
| `boot/` e `dracut/` | Política GRUB e conteúdo base dos initramfs. |
| `network/` e `systemd/` | NetworkManager, journald e serviço de usuário do Gaming Mode. |

O overlay local [prata-desktop](../overlays/prata-desktop/) faz parte do commit do projeto e é fornecido apenas ao target/replay. O repositório Gentoo mantém seu próprio [snapshot fixado](../manifests/gentoo-repository.lock). A composição vem de [packages/](../packages/). A receita física reaproveita a lista GNOME histórica, exclui GNOME Software e usa o Firefox de código-fonte no destino. A Live genérica conserva o Firefox binário.

Os manifestos anteriores à trilha física identificam artefatos históricos. Consulte a versão Git correspondente antes de usar scripts da Builder ou políticas da linha Plasma.
