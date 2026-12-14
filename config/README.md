# Configurações do PrataOS Personal Performance

Os scripts de build aplicam estas configurações às árvores do Target, do Replay, da Live e da Recovery. [Guia de construção](../docs/construir-live.md) · [Arquitetura](../ARCHITECTURE.md)

| Diretório | Configuração |
| --- | --- |
| `portage/` | Flags genéricas para Live/Recovery e Zen 3 para target/replay. USE/ABI32, exceções de toolchain e keywords precisas para Loupe, Bitwarden e Decibels. |
| `kernel/` | Fragmentos do K3 e variantes de teste. A construção UEFI usa o [Kconfig efetivo da referência](../manifests/live-uefi-20261213/k3.config) como base. |
| `locale/` e `keyboard/` | `pt_BR.UTF-8`, preferência ortográfica Mozilla, XKB `us+intl` e Compose da cedilha. |
| `desktop/` | Perfil plano do mouse como padrão GNOME, com ajuste pelo usuário. |
| `calamares/` | Sequência offline, idioma e teclado editáveis, partições, identidade, checagem de assinatura e geração de boot. |
| `boot/` e `dracut/` | Política GRUB da rota legada e configuração dos initramfs. Os scripts da rota UEFI empacotam o rEFInd. |
| `network/` e `systemd/` | NetworkManager, journald e serviço de usuário do Gaming Mode. |

O overlay local é instalado no Target, no Replay e na Live e fornece o Calamares da Live e o Decibels do Target. A receita UEFI fixa versões e opções de cada árvore pelo inventário. O Target compila o Firefox a partir do código-fonte e a Live usa o pacote binário. [Overlay prata-desktop](../overlays/prata-desktop/) · [Inventário de pacotes](../manifests/live-uefi-20261213/) · [Snapshot Gentoo](../manifests/gentoo-repository.lock)
