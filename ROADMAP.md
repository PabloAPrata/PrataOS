# ROADMAP.md — PrataOS GNOME + Calamares

**Decisão de 08/12/2026:** migrar para GNOME original e Calamares, sem personalizações visuais nem manutenção do instalador próprio. A edição KDE RC1 permanece na branch `master`; baseline auditada: `cac8fb807293e5c13b4dab3b80a0a8926e716305`. Os documentos e manifestos anteriores são registros históricos, não especificações da nova edição.

## Arquitetura e limites

- Gentoo AMD64, glibc, systemd, Portage, GNOME Wayland e GDM; sem temas, extensões ou branding personalizado de desktop/boot.
- Calamares para instalação offline, GRUB e Btrfs como arquitetura pretendida. Configurações e módulos devem ser validados no snapshot Gentoo fixado; não presumir compatibilidade.
- Preservar a Builder, os caches compatíveis, o lock Gentoo, as configurações K0/K1/K2, os artefatos existentes e a integração NVIDIA. Usar novos diretórios de rootfs e releases.
- Não usar os antigos initramfs personalizados na nova ISO: reutilizar os binários/módulos de kernel compatíveis, regenerar initramfs e registrar novos hashes. Não sobrescrever as releases KDE.
- Manter verificação de assinatura e integridade do payload antes de qualquer formatação, proteção da mídia de origem, confirmação explícita do disco, autenticação da sessão Live, limpeza após falha, e ausência de credenciais Live no sistema instalado. Calamares ainda precisa demonstrar essas propriedades.
- Preservar políticas gerais de segurança: sem gravações em discos físicos antes de homologação VMware e autorização específica, backup verificado e identificação do disco dedicado. Não transferir chaves privadas nem usar permissões administrativas globais.
- Qt pode permanecer como dependência do Calamares; remover o desktop KDE não significa proibir bibliotecas Qt/KDE necessárias.
- Não iniciar tuning nativo antes de obter uma baseline física funcional. Não adicionar novos recursos durante a migração.

## Checkpoints

| ID | Etapa | Estado |
| --- | --- | --- |
| G01 | Branch separada e baseline preservada | Operacional quando este patch for aplicado na branch correta |
| G02 | Remover Installer, assets e políticas específicas do KDE/COSMIC | Implementação local preparada; revisar diff e aplicar |
| G03 | Perfil GNOME/GDM, USE flags, resolução Portage e rootfs isolado | Próximo |
| G04 | Stage4 GNOME, initramfs padrão e validação de composição | Pendente |
| G05 | Calamares, instalação offline, integração GRUB/kernels, assinatura e testes negativos | Pendente |
| G06 | ISO UEFI, instalação VMware, primeiro boot e homologação física autorizada | Pendente |

## Ponto de retomada

G02 desativa os scripts de build de pacotes/Stage4/ISO específicos do KDE; o helper do splash também bloqueia os builds antigos de initramfs. A migração ainda não produz uma ISO. Os scripts de base e kernel/NVIDIA retidos são referência reutilizável; não execute os que usam caminhos da Builder antiga até G03/G04 os isolar. `artifacts/`, VMs e releases existentes não devem ser removidos.

G03 começa com resolução `emerge --pretend` em rootfs separado, conferência de atoms GNOME/GDM/Calamares no snapshot fixado, perfil systemd adequado, USE e dependências. Não instalar KDE Plasma/SDDM, não reaplicar os patches antigos de Polkit. Não considerar a lista histórica de pacotes Full como composição homologada. G05 deve exportar a chave pública da release e criar uma nova referência assinada; as referências Core/Full antigas não se aplicam à nova edição.

## Evidências

Não houve compilação GNOME, instalação Calamares nem teste real de boot nesta etapa. Os resultados de homologação da edição KDE permanecem no histórico e não homologam a nova edição.
