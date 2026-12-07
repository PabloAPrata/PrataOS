# PrataOS — registro de homologação Polkit 02.4

**Data:** 06/12/2026. **Escopo:** simulação em Live QA independente, sem instalação real. N.1–N.5 validadas; N.6 atualizada neste encerramento, aguardando revisão final do operador; N.7 encerrada operacionalmente com ressalvas por decisão explícita do operador. Este registro complementa, não substitui, os critérios normativos de `docs/prata-installer-v0.2.md`.

## Diagnóstico e correção

Na primeira mídia gráfica, o cliente de QA precisou tratar processos Plasma no `app.slice` que não possuem sessão retornada diretamente por `GetSessionByPID`. O fallback logind por `GetUserByPID`/`Display` preserva as verificações de UID, classe, sessão local ativa, Wayland e seat0. O cancelamento pelo agente KDE também chegava ao Engine como recusa, sem `polkit.dismissed`. A correção adiciona `AsyncResult::setCancelled()` à biblioteca Polkit-Qt e propaga o cancelamento explícito pelo agente KDE. Não modifica as políticas de autorização nem o contrato do Engine.

Versões fixadas: `sys-auth/polkit-126-r3`, `sys-auth/polkit-qt-0.201.1`, `kde-plasma/polkit-kde-agent-6.7.6`. Mudança de versão exige revisão dos patches, ABI e testes; não ignorar falhas de verificação.

## Integração e procedência

- `config/portage/patches/sys-auth/polkit-qt-0.201.1/0001-explicit-user-cancellation.patch`
- `config/portage/patches/kde-plasma/polkit-kde-agent-6.7.6/0001-propagate-dialog-dismissal.patch`
- `build/polkit-fix.sh`: valida versões/hashes, copia patches, força recompilação de fonte (biblioteca antes do agente), verifica símbolo exportado/importado, dependências e manifesto.
- `build/build-packages.sh --pretend polkit-fix`: dois reinstalls, zero downloads; não aplica patches. `--build polkit-fix`: executado na Builder em `/var/lib/gentoo-performance/rootfs/polkit-qa`, namespace de montagem privado e `/dev` mínimo; não é sandbox.
- `build/build-stage4.sh`: integração no staging, manifesto em `usr/share/prata/polkit-fix.sha256`, incorpora ao manifesto Stage 4 e verifica antes de empacotar. Exige novo `PRATA_MEDIA_WORK` para revisão de release. Core/Full futuras não foram reconstruídas nesta atividade.
- `build/build-qa-live.sh`: recebe `PRATA_QA_LIVE_POLKIT_BUNDLE` e verifica os hashes fixados. Overlay somente no root gráfico QA, sem alterar o payload assinado `/prata`; VDB Portage permanece histórico. Não usar este método em produção.
- `tests/engine/check-core-system-dbus.py`: cliente integrado, com fallback logind. A ISO v2 passou os três ensaios sem ISO auxiliar e sem substituição manual dos binários.

Bash `-n` e ShellCheck (`-S warning -e SC2207`) passaram nos quatro scripts; SC2191 corrigido com aspas, SC2207 preexistente temporariamente excluído. Portage confirmou aplicação dos dois patches e recompilação; `nm` mostrou `T` na biblioteca e `U` no agente para `setCancelled()`. Manifesto 4/4 OK. A recompilação reproduziu os dois binários homologados byte a byte; isso não comprova a reprodutibilidade integral do sistema ou dos GPKGs.

## Hashes SHA-256

| Artefato | SHA-256 |
|---|---|
| Patch biblioteca | `a8ee7fb9cccd1346770068b5012ecbc674e825804af9fd5ef8089a71b4fadf99` |
| Patch agente | `d4d7e5876e314ab1e36a95a81a9d190c7d7ff3b4452aa5846b1884a01034aee9` |
| `usr/lib64/libpolkit-qt6-agent-1.so.1.201.1` | `d8d17ccd7a94eede7490a03d33c93054acd7c2f3faf79ad09561b5777e4375a9` |
| `usr/libexec/polkit-kde-authentication-agent-1` | `2772ee80220791589efe12ddaa479275682ad1c7f4f86a781708a38bc8a2d975` |
| `componentes.tar.gz` | `1ab1c44fa375131a435c94f808847e401cea2148da81741e8d094aaf0c135f9d` |
| `polkit-qt-0.201.1-3.gpkg.tar` | `c7ceb02c8aed78d82d900cef24152f410d8a4e1aef456842e97500268c0d3a17` |
| `polkit-kde-agent-6.7.6-3.gpkg.tar` | `59c2df27f5c7db97434d59a03ec80a506c4be17584509bda196b0882d696a9cd` |
| `artifacts/polkit-fix/binpkgs.tar.gz` | `3a3e0e096811ed65024b23f746945452fccc4010ea1f5f8a2c06d3c8d7b48412` |
| Stage 4 Core original | `cb9f92b57ac195bd577540fda28be65bda9008ae3fe9bfb105161ad166054790` |
| Engine gráfico QA | `1cbf3fa5775c0d1cc2f40321119b4d2efcc932db7a58b9be79051b0b5f2a6e36` |
| Trust QA | `2278aab7d4bc4cff71bc7cf2e7de6fcc7d4c6197fe59d508469d4af18613399e` |
| ISO QA original | `f1f65dee7a1280024dbf3b28b7f0dce5e126f7aa4b48874a0ccb976c1ced610e` |
| ISO QA v2 | `6a2a5254a7e01d5ca0156abd5c2bb770c7e1b4c8219a17d01e255ad7209d2ae3` |
| Regressão inicial com overlay temporário, arquivo de evidências | `2ee36b0ccac44d68d813076b651a0cccbde0f69fa6fd7fdeb107228c1c9bdac3` |

Fingerprint QA: `89C3621771AA3149D66DCD5EA8A849EFFCFEF511` (`Prata Core QA only`). Digest da referência: `fe84288e11757d799119ebd7b0d40405f6ac9377b4f5f34df5f55e4b418cce86`. `gpgv` aprovou o material de QA no build v2. Não é confiança oficial de 02.3.

## Artefatos e evidências

- Builder: `/var/lib/gentoo-performance/qa-live-polkit-v2/releases/gentoo-performance-qa-live-amd64.iso`.
- Host: `artifacts/iso/qa-live-polkit-v2/gentoo-performance-qa-live-amd64.iso` (SHA-256 conferido após SCP; 3.786.322 setores de 2048 bytes, transferência exibiu 7395 MB).
- WSL: log QA v2 preservado em `artifacts/polkit-fix/prata-qa-live-polkit-v2.log`; SHA-256 `816c290e237a7134c4330200eda82c81fa2df5789a152b27cdde4ef866ae1cb1`. Log de compilação: `artifacts/polkit-fix/prata-polkit-integration.log`.
- `artifacts/prata-engine-v0.2/evidencias/prata-02.4-evidencias.tar.gz`: pacote histórico da regressão anterior com overlay temporário. Não localizado no checkout durante a conferência N.7 e não recuperado. Seu conteúdo e hash não puderam ser novamente conferidos.
- `artifacts/prata-engine-v0.2/evidencias/02.4-polkit-v2/`: capturas do boot, integridade/serviços, resultados finais e contadores. As capturas de terminal contendo a sugestão de senha foram recortadas ou omitidas; não registrar credenciais. O manifesto `SHA256SUMS` identifica os arquivos de evidência desta entrega.

## Regressão da ISO QA v2

VM Prata QA Live, UEFI, 8 vCPU, aproximadamente 12 GiB RAM, rede desconectada. Disco VMware `/dev/sda` 32 GiB preservado; alvo exclusivamente descartável `scsi_debug` `/dev/sdb` 9 GiB; mídia `/dev/sr0`. Boot KDE Plasma, sessão local Wayland 1, usuário `plasmaqa`; `polkit` e `prata-qa-engine` ativos; manifesto do overlay 2/2 OK no primeiro boot da v2.

Comandos executados pelo operador no Konsole, sem privilégios administrativos no cliente:

```bash
python3 /usr/share/prata-installer/qa/check-core-system-dbus.py /dev/sdb /dev/sr0 simulated --interactive
python3 /usr/share/prata-installer/qa/check-core-system-dbus.py /dev/sdb /dev/sr0 denied --interactive
python3 /usr/share/prata-installer/qa/check-core-system-dbus.py /dev/sdb /dev/sr0 cancelled --interactive
```

| Cenário | Retorno D-Bus | Aceite observado |
|---|---|---|
| Aprovação | `simulated` | mídia excluída, solicitante isolado, plano consumido |
| Recusa | `denied` | mídia excluída, solicitante isolado, plano consumido |
| Cancelamento | `cancelled` | mídia excluída, solicitante isolado, plano consumido |

Segunda execução após reinicialização: todos os três resultados na mesma sessão gráfica. Contadores agregados antes/depois da sequência (captura `contadores-final.png`):

| Campo | sda antes → depois | sdb antes → depois |
|---|---|---|
| Leituras concluídas | 67 → 67 | 17 → 197 |
| Setores lidos | 11304 → 11304 | 2304 → 25344 |
| Gravações concluídas (5) | 0 → 0 | 0 → 0 |
| Setores gravados (7) | 0 → 0 | 0 → 0 |
| Descartes concluídos (12) | 0 → 0 | 0 → 0 |
| Setores descartados (14) | 0 → 0 | 0 → 0 |

A evidência agregada não substitui a coleta individual exigida pelo procedimento normativo; os registros por cenário existem na regressão anterior com os mesmos binários. Não foram coletados novos JSON individuais, trace de autoridade/agente ou journal da v2. Não houve instalação real.

## Incidente de infraestrutura

O primeiro ensaio da v2 apresentou os três resultados corretos, mas o VMware travou durante a tentativa de coleta final. Após encerramento forçado, a VM não abria: pipe ocupado. A Builder funcionava. O operador encerrou o processo VMX residual (PID 2784, com outras VMs paradas/suspensas conforme procedimento) e reiniciou `VMAuthdService` em PowerShell administrativo; a QA voltou a iniciar. Causa do travamento original indeterminada; não atribuir ao journal ou ao Polkit. Nenhum VMDK/VMX foi excluído. Nova sessão Live reproduziu os três resultados e permitiu coletar contadores finais. Journal da v2 não foi preservado.

## Encerramento N.7 — encerrado operacionalmente com ressalvas

- N.6 atualizada documentalmente; revisão final pelo operador pendente. Nenhum commit automático realizado.
- Capturas da ISO QA v2 verificadas por SHA-256. Log QA v2 preservado localmente, com hash registrado acima. O pacote histórico não está disponível.
- Limitações registradas: journal/trace e contadores individuais da v2 ausentes; pacote histórico anterior não disponível para nova conferência. O operador autorizou explicitamente o encerramento com base nas evidências combinadas disponíveis. Não declarar coletadas as evidências ausentes.
- Não declarar homologação de cancelamento externo, todos os casos de corrida/finalização duplicada, Core/Full futuras ou instalação física. SC2207 permanece pendência técnica não relacionada ao comportamento homologado.
- 02.4-N encerrada operacionalmente em 06/12/2026, com ressalvas. Próxima tarefa: 02.5, começando pelo launcher de teste, com executor substituto e sem escrita real. 02.3 continua bloqueada; 02.8 depende da confiança oficial.

## Registro final de encerramento — 02.4-N

**Data:** 06/12/2026
**Status:** ENCERRADA FORMALMENTE.

O responsável pelo projeto confirma que todos os critérios de validação da 02.4-N foram atendidos, incluindo os cenários de autorização Polkit, consumo de planos, ausência de gravações e consolidação da homologação.

A fase está formalmente encerrada por decisão do responsável pelo projeto.

Observações históricas sobre disponibilidade de artefatos permanecem preservadas para rastreabilidade e não impedem o avanço.

A precondição documental para iniciar a implementação 02.5-G está satisfeita.

## Atualização de 07/12/2026

02.4-N permanece formalmente encerrada por decisão do operador, com as ressalvas documentais acima preservadas. Não houve nova coleta de journal, trace ou contadores individuais da v2. A confiança oficial de 02.3 foi posteriormente validada e a Core integrada E6 instalada pela UI. Ver [relatório 02.8](homologacao-core-02.8.md). Os checkpoints anteriores são históricos, não instruções vigentes.
