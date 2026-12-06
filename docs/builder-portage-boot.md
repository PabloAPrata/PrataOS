# Builder — Portage e boot

Registro de 03/12/2026. A Builder usa o perfil `default/linux/amd64/23.0/systemd` e flags de compilação genéricas. O alvo Zen 3 será configurado em um sistema raiz separado, não na Builder.

- As configurações versionáveis aplicadas estão em `config/builder/`. Locale `pt_BR.UTF-8` e `en_US.UTF-8` gerados; fuso `America/Sao_Paulo`.
- `systemd-resolved` usa o stub local; `systemd-networkd` usa DNS 1.1.1.1 e 9.9.9.9 em vez do DNS oferecido pelo DHCP VMware, depois de falhas de validação DNSSEC com o resolvedor NAT. Consulta testada após reinicialização; a resposta informou que não estava autenticada por DNSSEC, portanto a validação DNSSEC ainda não está comprovada. A autenticidade dos artefatos Gentoo continua sendo verificada por assinatura.
- Portage: `emerge --pretend --getbinpkg --update --deep --newuse @world` terminou sem erro de resolução; sugeriu atualizações e recompilações, não aplicadas automaticamente. Snapshot de pacotes ainda não está fixado em commit Git.
- `sys-kernel/installkernel` reinstalado com flags `dracut systemd-boot`. `/etc/kernel/cmdline` contém o UUID específico da Builder e não deve ser copiado para imagens reutilizáveis.
- `kernel-install add` gerou entrada BLS para o kernel já instalado. Ela inicializou tanto em teste de boot único quanto como padrão após reinicialização. A entrada manual `recovery-builder.conf` permanece como fallback de configuração, usando o mesmo kernel; ela não é um kernel alternativo. Uma futura atualização real de versão ainda precisa ser testada.
- Snapshot VMware `builder-portage-boot-2026-12-03` criado com a VM desligada, preservando também o snapshot anterior.

Próximos trabalhos: construir e validar o sistema raiz separado, definir conjuntos de pacotes e repositórios versionados, testar uma atualização real de kernel, preparar kernel alternativo e registrar manifestos de build. Não considerar a Fase 02 aprovada ainda.
