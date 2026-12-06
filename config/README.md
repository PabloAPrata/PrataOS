# PrataOS — correção Polkit 02.4-M/N

Patches para fontes fornecidos de polkit-qt 0.201.1 e polkit-kde-agent 6.7.6. Aplicar primeiro a biblioteca e depois o agente, em rootfs de QA isolado. O primeiro patch acrescenta um método à API sem alterar a assinatura dos métodos existentes; o segundo propaga explicitamente o cancelamento do diálogo e impede finalização duplicada nesse caminho. Não altera o Engine nem políticas Polkit. A regressão funcional dos três cenários foi aprovada na VM Live com overlay temporário em 06/12/2026; a nova ISO QA v2 também passou a regressão; promoção de Core/Full continua pendente.

## Antes de compilar
Verificar ebuilds, patches Gentoo existentes, USE, ABI e espaço disponível; confirmar que os patches aplicam sobre os fontes preparados pelo Portage. Usar versões exatas, snapshot existente, sem atualização de dependências. Não modificar rootfs Core/Full nem caches de produção; preservar binpkgs originais. Os caminhos config/portage/patches estão integrados ao build; Portage consome /etc/portage/patches no rootfs de teste.

## Aceite
- Compilar biblioteca e agente contra a mesma ABI Qt6 e verificar símbolos/dependências.
- Validar aprovação, recusa após tentativas inválidas e cancelamento pelo botão, em sessão Wayland local real; verificar resposta D-Bus e plano consumido, zero gravações/descartes/flushes, mesma identidade e diskseq.
- Capturar BeginAuthentication e CheckAuthorization: cancelamento deve retornar erro Cancelled do agente e polkit.dismissed da autoridade; recusa não deve conter esse marcador.
- Testar cancelamento repetido, nova autenticação após cancelamento, cancelamento externo e ausência de crashes/finalização duplicada.
- Não promover se qualquer cenário falhar; rollback pelos binpkgs originais ou descarte do ambiente QA.

Validação histórica inicial (antes da compilação): aplicação a seco sem fuzz nos dois tarballs originais. Posteriormente, o Portage confirmou aplicação dos dois patches, recompilação e exportação de `setCancelled()`. A regressão real dos três cenários passou com os binários instalados temporariamente no Live.

## Integração implementada — 02.4-N.2

- `build/polkit-fix.sh`: verifica versões e hashes dos patches; recompila biblioteca e agente nessa ordem, sem reutilizar binpkgs antigos; verifica símbolos, dependências e registra hashes.
- `build/build-stage4.sh`: executa a recompilação no staging da futura Core/Full, preservando rootfs de origem. Exige diretório `PRATA_MEDIA_WORK` novo quando a release já existe. Não executar agora sem autorização. A Full gráfica definitiva deve usar o Stage 4 corrigido.
- `build/build-packages.sh --pretend polkit-fix` / `--build polkit-fix`: grupo explícito para o rootfs experimental `polkit-qa`. Outros grupos mantêm o comportamento anterior. O grupo experimental usa namespace de montagem privado e `/dev` mínimo. `--build` exige autorização. O preflight não instala patches; estes são verificados e copiados apenas na compilação.
- `build/build-qa-live.sh`: exige `PRATA_QA_LIVE_POLKIT_BUNDLE` apontando para `componentes.tar.gz` com SHA-256 `1ab1c44fa375131a435c94f808847e401cea2148da81741e8d094aaf0c135f9d`. Aplica o overlay somente ao root gráfico QA, sem alterar o payload original assinado. Use novo `PRATA_QA_LIVE_WORK`/`PRATA_QA_LIVE_RELEASE`. O VDB Portage do Live permanece histórico; manifesto separado registra o overlay. Não use este método em release.
- Cliente Python já contém o fallback logind validado; não foi alterado nesta integração. O build QA fixa seu SHA-256 (alterações futuras requerem revisão explícita).
- Evidências: `artifacts/prata-engine-v0.2/evidencias/prata-02.4-evidencias.tar.gz`, SHA-256 `2ee36b0ccac44d68d813076b651a0cccbde0f69fa6fd7fdeb107228c1c9bdac3`.
- Validados: build integrado, binpkgs exportados, hashes internos e regressão real da QA v2. Pendentes: testes adicionais de cancelamento externo/repetido isolado previstos acima, nova Core/Full e encerramento formal N.7. Não declarar resultados não coletados.
- Os demais grupos do script histórico e o Stage 4 usam mounts do host Builder; namespace não é sandbox. Executar apenas na Builder autorizada, sem passthrough de discos físicos, e não em paralelo com outros builds. A correção não altera esses mecanismos históricos.

02.4-N.1–N.5 validadas; N.6 preparada para aplicação e revisão pelo operador; N.7 (encerramento formal) pendente. 02.5 é o próximo checkpoint funcional após N.7, com launcher de teste e sem escrita real; 02.3 permanece bloqueada. Ver `docs/qa-polkit-02.4.md` para evidências, hashes e limites.
