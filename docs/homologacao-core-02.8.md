# Homologação Core — Installer 02.8

**Data:** 07/12/2026 · **Resultado:** validado no escopo de instalação Core em VMware. Não é aprovação da Full, hardware físico ou release 1.0.

## 1. Ambiente e evidências

VM `PrataOS-Core-028`, VMware Workstation, firmware UEFI, Secure Boot desabilitado conforme configuração de ensaio, 4 vCPUs, 8 GiB, VMDK SCSI dedicado 80 GiB (85,90 GB), rede desconectada. O operador autorizou escrita apenas no disco descartável da VM. `disk.EnableUUID = "TRUE"` habilitou a identidade persistente. Live K0 `6.18.65-gentoo-dist-bin`; sistema instalado K1 `6.18.65-gentoo-prata-k1`. A rota produtiva foi habilitada temporariamente com `--system-install`, senha administrativa Live e console de diagnóstico; não são configurações de release.

Fontes desta consolidação: logs de terminal e capturas enviados pelo operador em 06–07/12/2026. Capturas de conclusão e boot: `image(20261207-204713).webp`, `image(20261207-204937).webp`, `image(20261207-205111).webp`. Logs de build E5 e E6: `Texto colado(20261207-174727).txt` e `Texto colado(20261207-195531).txt`. Nomes identificam os anexos da sessão, não arquivos confirmados no checkout. Preservar cópias em `artifacts/qa/02.8/` se disponíveis; não registrar senhas, chave privada ou dados pessoais desnecessários. Não houve nova execução de testes nesta atualização.

## 2. Procedência

| Artefato | SHA-256 |
|---|---|
| ISO Core candidata 05/12 | `1c3aadb403e352a7db08887b803bf5c03c5622b388ef189f94e8c69b367346af` |
| Stage4 Core candidata | `cf14133ffc3ae72c1ea14596c65fedf84b485ed023ece2131b36026da0f9e742` |
| Manifesto de payload oficial | `37544f7d5f4f9b164ffe63aa910f67cf1f7b9080362721f47f4dc4d4116a114d` |
| ISO integrada D | `d1cea048c8768a4374b06078c32115350185d0f3c1f06e6a60a2d8bd7dcee556` |
| ISO integrada E5 | `41de60b59a563669de15b0e3a1945615bf8f6fe048b46f901309c89cb86d982d` |
| ISO integrada E6 | `e173a8d785ecdd607f4b6ddb000de8d7da3e382a906b1e5e359bd4742451ef6e` |

Fingerprint oficial RSA4096: `13B8F5DD20CBE688F0D65BB2F5B6F9CB4307A0DC`, identidade PrataOS Release Signing, assinatura 06/12/2026. Chave privada permanece fora do repositório/mídia. `gpgv` confirmou assinatura; quatro blobs (Stage4, K0, K1, NVIDIA K2) conferidos após reextração da E6. A referência oficial é distinta da QA 02.4. Não inferir homologação de K2/NVIDIA a partir dos checksums.

ISO E6: `artifacts/iso/qa-028e6/prata-core-installer-028e6-amd64.iso` (caminho de transferência previsto); Builder: `/var/lib/gentoo-performance/qa-028e6.hgX70WhW/prata-core-installer-028e6-amd64.iso`. 3 774 371 setores de 2048 bytes, 7 729 911 808 bytes calculados; `stat` local não reconferido nesta atualização. Volume `PRATA_QA_LIVE`; Catalyst/GRUB UEFI. Stage4 de 828 registros, nove apps, sem Kate; não houve rebuild do payload. A E6 reutiliza os binários E5 (Engine `b6b62c23de29867b1797858abfda6b82eeb952b07cbff997cb89a924d215f4ad`, Installer `e66a1430fbe2f91ba6e4fcfa247c4fd341f638b40d9f41bfc4d4edd43a2fe499`).

## 3. Evolução da integração

| Etapa | Evidência/resultado |
|---|---|
| 02.8-A | Confiança oficial gerada e verificada; referência adulterada recusada em WSL2. |
| 02.8-B/C | Engine produtivo, Qt/QML, D-Bus e memfd de credenciais integrados. |
| 02.8-D | Compilação nativa Rust/GCC/Qt 6.11.3; replay GPT falhou por sobreposição; Catalyst resolveu. |
| 02.8-E inicial | Boot Live, UI e inventário; ausência de WWN corrigida na configuração VMware. Primeira recusa após autenticação; expiração foi hipótese, não causa comprovada. Preflight manual passou em 11,152 s. |
| 02.8-E4 | Plano reivindicado sobrevive ao TTL original durante autenticação, preservando uso único/revalidação; teste de regressão aprovado. |
| 02.8-E5A/B/C | Revisão sem expiração, confirmação visual, GB decimais, nome completo, teclado EUA Internacional, atalhos e configuração de energia Live. Contrato PrepareInstall atualizado de stss para stssss, fixture QA corrigida. |
| 02.8-E5 | `--system` após reinício causou recusa; ativação produtiva restaurada. Falha de storage com mkfs.fat ausente; ferramenta integrada temporariamente. Falha de configure com @home 0700; correção de permissões aplicada. |
| 02.8-E6 | Reempacotamento com mkfs.fat, scripts corrigidos e checagem de dependências; VMDK anterior preservado, novo VMDK utilizado. UI confirmou sete fases completas. |
| 02.8-F | Boot independente K1 e login Plasma Wayland, sem ISO, zero unidades systemd falhas. |

## 4. Resultado observado

- Rust: 60 testes unitários aprovados, 5 inicialmente ignorados; 4 testes privados D-Bus executados e aprovados após correção da fixture; teste `signed_core_runtime_on_gentoo` do harness específico não executado nessa suíte. O ensaio E6 fornece evidência funcional distinta de confiança e instalação.
- Qt: 5/5 suítes CTest após E5C, 19,26 s no WSL2. Não confundir número de suítes com número de casos. Renderização/teclado Live demonstrados; goldens e acessibilidade da release permanecem pendentes.
- Sete fases confirmadas pela interface: `validate`, `verify_media`, `storage`, `deploy`, `configure`, `boot`, `finalize`.
- Boot K1, login de conta comum, nome completo visível (truncado pelo greeter), hostname `prata`, sessão Plasma Wayland. EFI FAT32 em `/boot`; Btrfs em `/dev/sda2` com 65,6 GiB livres e 15% ocupados no registro.
- Oito subvolumes montados: `@root` → `/`, `@home` → `/home`, `@games` → `/srv/games`, `@ai` → `/srv/ai`, `@render` → `/srv/render`, `@cache` → `/var/cache`, `@snapshots` → `/.snapshots`, `@swap` → `/swap`. `systemctl --failed`: 0 loaded units listed.

## 5. Limites e próximos passos

Encerrar 02.8; preservar VM de referência, mídias e evidências. 02.9 e 02.10 continuam pendentes (novos VMDKs isolados e autorização apropriada), assim como Full 03.x, C03 integral, Recovery/regressões previstas e D01–D04. O login não prova Setup, persistência de teclado, apps, rede, áudio ou desempenho. A suspensão e o bloqueio foram desabilitados na configuração da mídia, mas o ensaio de inatividade não foi documentado.

Antes da release: integrar dosfstools de forma permanente, conservar correções Btrfs e checagens no build oficial, especificar autorização Live sem senha extra com modelo de ameaça e testes negativos, verificar teclado instalado, melhorar diagnósticos, definir e aprovar tela de login/identidade visual, executar os gates de Setup/v1.0. Ver `backlog-instalacao.md`. Não alterar goldens ou aprovar tema visual sem decisão do operador. Dual boot e Prata Disk Utility são propostas futuras, sem inclusão automática no escopo 1.0. Nenhum commit, promoção de ISO ou alteração de máquina foi realizada nesta consolidação.
