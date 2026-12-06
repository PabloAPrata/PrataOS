# Rootfs Zen 3 inicial

Em 03/12/2026 foi criado `/var/lib/gentoo-performance/rootfs/zen3` dentro da Builder, separado do sistema da VM. O Stage 3 AMD64 systemd de 29/11/2026 foi verificado pela assinatura OpenPGP do Gentoo e extraído com atributos e IDs numéricos. Uma cópia local do snapshot Gentoo de 03/12/2026 foi colocada no rootfs; sua data é registrada no manifesto, mas um commit Git do repositório Gentoo ainda não está fixado.

O perfil é `default/linux/amd64/23.0/systemd`, com multilib. `config/portage/make.conf` define as flags Zen 3 para futuras compilações e não altera a Builder. O Stage 3 extraído ainda contém pacotes genéricos: não está todo compilado para Zen 3. O repositório deste projeto ainda não tem commit; o manifesto registra isso explicitamente.

Validação em chroot: geração dos locales; compilação e execução de programas C mínimos em 32 e 64 bits com `-march=znver3`; resolução simulada de `@world`, NetworkManager e btrfs-progs. O NetworkManager exigiu `net-wireless/wpa_supplicant dbus`, registrado em `config/portage/package.use/base`. As ferramentas de rede e Btrfs ainda não foram instaladas no rootfs. O teste de programas mínimos e as flags observadas na VM não comprovam todas as instruções que builds reais podem emitir.

As montagens temporárias foram removidas após o teste. Verificou-se a ausência de machine-id, chave privada SSH do host e authorized_keys da Builder. Isso não substitui uma auditoria completa de higienização da futura imagem.

Scripts: `build/build-rootfs.sh` cria um rootfs novo e se recusa a sobrescrever um existente; `tests/rootfs/check.sh` valida o caminho fixo na Builder. O primeiro script ainda depende de snapshot do repositório da Builder e do timestamp fixado; não é uma reconstrução totalmente reproduzível. O snapshot VMware `rootfs-zen3-base-2026-12-03` preserva este estado com a VM desligada.

Pendências: definir e instalar pacotes base, configurar rede e serviços do alvo, fixar commits de projeto e Gentoo, conferir CPU_FLAGS_X86 e instruções para cargas reais, gerar binpkgs e validar o sistema raiz em boot. A Fase 02 não está concluída.

## Atualizacao de 03/12/2026

A descricao acima preserva o estado inicial. Posteriormente a Fase 02 instalou a base, alterou o make.conf do rootfs para flags genericas devido a instrucoes nao expostas pela VM e confirmou boot em uma copia na Testing. Consulte `fase-02-sistema-raiz.md` para o estado atual.
