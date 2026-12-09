# PrataOS — Pendência técnica NVIDIA RETHUNK

**Data:** 2026-12-09  
**Identificador sugerido:** K3-NV-RETHUNK-001  
**Estado:** diagnóstico sustentado por evidências; correção adiada para investigação posterior  
**Prioridade sugerida:** alta para segurança; não bloqueante para geração de ISO experimental em ambiente controlado; pendente para aprovação da release definitiva.

## 1. Ambiente e contexto

- PrataOS Personal Performance, Gentoo, Ryzen 7 5700X (Zen 3, 8c/16t), 32 GB RAM, RTX 5060 Ti (Blackwell).
- K3 Linux 7.3.7 Gentoo, release experimental `7.3.7-gentoo-prata-k3-baseline-audit`, GCC 16.2.1, GNU ld 2.47, pahole 1.31.
- NVIDIA 620.85.02: módulos de kernel abertos, userspace proprietário da mesma versão planejado. Snapshot Gentoo fixado em `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`.
- K3 especializado: 2.683 opções integradas e 3.431 modulares na configuração auditada; reprodução a partir dos fragmentos validada. `-march=znver3 -mtune=znver3 -O2` confirmado no log do kernel. BTF habilitado.
- K3 compilado em 18m16,675s na retomada após instalar `bc`; NVIDIA compilado em 1m17,655s após corrigir o uso de `time` no Bash. Ambos com `-j14`.
- Não houve instalação no host nem carregamento dos módulos experimentais.

## 2. Sintoma e resultados

O build NVIDIA terminou com sucesso, mas o Objtool emitiu:

```text
nvidia.o: warning: objtool: ... 'naked' return found in MITIGATION_RETHUNK build
```

| Medição | Resultado |
|---|---:|
| Total de linhas com `warning:` | 11.887 |
| Linhas com `'naked' return found` | 11.884 |
| Outros avisos | 3 (variáveis não utilizadas) |
| Arquivo apontado pelos 11.884 avisos | `nvidia.o` |
| Instruções `ret`/`retq` no objeto OS-agnostic, pelo filtro utilizado | 19.177 |
| Linhas do log inteiro com `-mfunction-return=thunk-extern` | 434 |
| Linhas do log inteiro com `-mharden-sls=all` | 209 |
| Linhas do log inteiro com `-mindirect-branch=thunk-extern` | 1.555 |
| Símbolo `__x86_return_thunk` em `nv-kernel.o_binary`, pelo filtro `nm` | Não apareceu |
| Símbolos `__x86_indirect_thunk_*` | Presentes, referências externas |

Essas contagens não equivalem ao número de funções vulneráveis ou de caminhos executados. As contagens de flags são do log global, não de cada unidade de compilação.

Configuração observada:

```ini
CONFIG_MITIGATION_RETPOLINE=y
CONFIG_MITIGATION_RETHUNK=y
CONFIG_MITIGATION_SRSO=y
# CONFIG_OBJTOOL_WERROR is not set
CONFIG_DEBUG_INFO_BTF=y
CONFIG_DEBUG_INFO_BTF_MODULES=y
```

A ausência de `OBJTOOL_WERROR` permite o término do build apesar desses avisos. Não foi alterada para ocultar este problema.

### Artefatos NVIDIA

| Módulo | Tamanho aproximado | Licença informada |
|---|---:|---|
| nvidia.ko | 41 MiB | Dual MIT/GPL |
| nvidia-drm.ko | 5,9 MiB | Dual MIT/GPL |
| nvidia-modeset.ko | 4,3 MiB | Dual MIT/GPL |
| nvidia-uvm.ko | 58 MiB | Dual MIT/GPL |
| nvidia-peermem.ko | 400 KiB | Dual BSD/GPL |

Todos retornaram versão 620.85.02, vermagic `7.3.7-gentoo-prata-k3-baseline-audit SMP preempt mod_unload` e seções `.BTF` e `.BTF.base`. O `nvidia.ko` também apresentou `.BTF_ids`.

O staging isolado `k3-stage.vmTk0f` ocupou 367 MiB; `depmod -e -F System.map` não apresentou avisos e `modprobe --show-depends nvidia_drm` resolveu a cadeia WMI/ACPI/TTM/NVIDIA. Isso confirma resolução estática de dependências, não carregamento real, segurança ou estabilidade.

## 3. Diagnóstico local

O Makefile principal cria links simbólicos após construir as partes independentes do sistema operacional:

```text
kernel-open/nvidia/nv-kernel.o_binary -> ../../src/nvidia/_out/Linux_x86_64/nv-kernel.o
kernel-open/nvidia-modeset/nv-modeset-kernel.o_binary -> ../../src/nvidia-modeset/_out/Linux_x86_64/nv-modeset-kernel.o
```

Esses objetos foram gerados pela compilação local, não são blobs pré-compilados fornecidos como tal. O alvo `modules` depende deles antes de executar o build em `kernel-open/`.

O log de inspeção de 09/12/2026 mostra:

- `src/nvidia/Makefile`, linhas 197–204: flags condicionais para proteção de fluxo e retpoline, incluindo `-mindirect-branch=thunk-extern`, sem a flag `-mfunction-return=thunk-extern` no trecho inspecionado.
- `src/nvidia-modeset/Makefile`, linhas 171–179: inclui `-mfunction-return=thunk-extern` na linha 176.
- `utils.mk`, linhas 47 e 89: existe `EXTRA_CFLAGS`, posteriormente acrescentado a `CFLAGS`. É um possível ponto para experimentar, não uma correção validada.
- O filtro `nm` no objeto OS-agnostic principal mostrou referências aos thunks indiretos para vários registradores, mas nenhuma referência a `__x86_return_thunk`.

**Causa principal fortemente sustentada:** a compilação independente do Kbuild da parte principal `nv-kernel.o` não aplica a mesma transformação de retornos de função usada no kernel com RETHUNK. Isso é coerente com os retornos diretos detectados e com a concentração dos avisos em `nvidia.o`. Ainda não foi rastreada individualmente a origem de cada aviso nem testada uma correção.

## 4. Referências externas verificadas

- NVIDIA, [issue #1077](https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1077), aberta em 25/03/2026, ainda aberta na consulta. Em 30/03/2026 um colaborador reconheceu o problema de compilar a parte OS-agnostic sem o thunk de retorno. Em 10/10/2026, outro participante relatou que a introdução da flag no modeset na versão 615.71.09 foi acompanhada de avisos de thunk não corrigido em execução, atribuindo-os a metadados de locais de retorno ausentes. É um relato anterior, não confirmação de que a versão 620.85.02 tenha o mesmo comportamento no modeset.
- Linux, [documentação de SRSO](https://docs.kernel.org/admin-guide/hw-vuln/srso.html): descreve a mitigação Safe RET, que depende de uma sequência protegida de retorno, incluindo tratamento específico de Zen 3/4. A configuração do kernel sozinha não prova que toda rotina de módulo externo siga o mecanismo.

## 5. Impacto e decisão de adiamento

| Dimensão | Avaliação |
|---|---|
| Build | Não bloqueado |
| Integração estática | Aprovada no staging |
| Desempenho | Não medido; não é possível afirmar ausência de impacto |
| Estabilidade | Não testada em hardware; possíveis problemas de execução precisam ser investigados |
| Segurança | Potencial lacuna de mitigação de execução especulativa (especialmente relevante para Zen 3/SRSO); não é uma vulnerabilidade explorável demonstrada nesta configuração |

**Decisão proposta:** preservar o baseline NVIDIA 620.85.02 sem patch experimental adicional por enquanto; avançar na receita e ISO de teste controlada. Não considerar o driver definitivamente aprovado. O adiamento é condicional: investigar imediatamente se surgirem falhas, avisos de thunk em execução, regressões ou sinais de instabilidade. Antes de release/uso normal, avaliar e tratar ou justificar formalmente o risco de segurança, mesmo que FPS e estabilidade sejam satisfatórios. Nenhum teste físico foi feito até este registro.

Não desabilitar `MITIGATION_RETHUNK`, `MITIGATION_SRSO`, `MITIGATION_RETPOLINE` nem usar `mitigations=off`. Não marcar objetos como não convencionais nem esconder avisos como substituto de uma correção. Não aplicar cegamente `-mfunction-return=thunk-extern` a todo o build: o relato upstream indica que a geração dos metadados de retorno também deve ser verificada.

## 6. Preservação das evidências

Diretório de auditoria:

```bash
AUDIT="$HOME/prata-auditoria-20261209-093415"
K3_WORK="$AUDIT/k3-source"
K3_OBJ="$AUDIT/k3-obj"
NV_SRC="$AUDIT/nvidia-620.85.02/NVIDIA-kernel-module-source-620.85.02"
```

Manter `nvidia-build.log`, `k3-build.log`, `k3-depmod.log`, `k3-modules-install.log`, `.config` final, fontes e objetos atuais como baseline. Não sobrescrever os logs em experiências futuras. Não versionar binários grandes ou logs privados no Git; versionar a nota, patches e resultados resumidos, com checksums quando disponíveis. Sugestão de destino desta nota: `docs/workstation/nvidia-rethunk.md`.

Consultas não destrutivas para reproduzir as evidências:

```bash
grep -c 'warning:' "$AUDIT/nvidia-build.log"
grep -c "'naked' return found" "$AUDIT/nvidia-build.log"
grep "'naked' return found" "$AUDIT/nvidia-build.log" |
    awk -F ': warning:' '{print $1}' | sort | uniq -c

grep -nE 'mfunction-return|mharden-sls|mindirect-branch|EXTRA_CFLAGS' \
    "$NV_SRC/src/nvidia/Makefile" \
    "$NV_SRC/src/nvidia-modeset/Makefile" "$NV_SRC/utils.mk"

nm "$NV_SRC/kernel-open/nvidia/nv-kernel.o_binary" |
    grep -E '__x86_return_thunk|__x86_indirect_thunk'

objdump -d "$NV_SRC/kernel-open/nvidia/nv-kernel.o_binary" |
    grep -E '\sret[q]?\s*$' | wc -l
```

## 7. Plano para resolver posteriormente

1. Conferir atualizações upstream, patches Gentoo e a issue #1077; não mudar o snapshot de produção silenciosamente.
2. Em uma cópia separada das fontes e dos artefatos, conferir comandos reais por unidade de compilação e relocações dos objetos OS-agnostic; examinar `.return_sites` nos objetos e módulos finais com `readelf -SW` e `readelf -rW`, além de `objdump` e `nm`. Ausência/presença de uma seção isolada não é prova suficiente; confrontar com o fluxo de Objtool e carregador de módulos do Linux 7.3.7.
3. Priorizar correção upstream compatível. Se necessário, experimentar patch restrito à parte OS-agnostic, combinando flags de compilação adequadas e processamento correto dos locais de retorno. Verificar `-mfunction-return=thunk-extern` e `-mharden-sls=all` conforme o Kbuild; não alterar indiscriminadamente flags de userspace. Verificar se os thunks e metadados são resolvidos e tratados no carregamento.
4. Recompilar NVIDIA em área isolada (`-j14`, mesmo GCC e mesmo K3, `SYSSRC` e `SYSOUT` explícitos, `CFLAGS/CXXFLAGS=-g0` conforme baseline). Tempo observado do baseline: ~1m18s; duração de experiência limpa não garantida. Antes de compilações longas, informar estimativas de RAM, CPU, disco e risco sem swap.
5. Comparar avisos, seções de retorno, BTF, versão, vermagic, resolução de símbolos e dependências. Não confundir redução de avisos com correção de segurança. Conferir separadamente `nvidia-modeset`, inclusive o cenário de thunk não corrigido reportado upstream.
6. Testar baseline e candidato em hardware, com fallback K0 e plano de recuperação. Verificar inicialização, GDM/GNOME Wayland, OpenGL, Vulkan 64/32 bits, jogos, CUDA se aplicável, suspensão/retomada, áudio HDMI/DP e estabilidade sob carga. Uma VM comum sem passthrough da RTX não valida o driver físico.
7. No sistema realmente iniciado com K3 e NVIDIA, conferir `uname -r`, `nvidia-smi`, módulos, estado das mitigações em `/sys/devices/system/cpu/vulnerabilities/`, e mensagens do kernel. Exemplo de triagem:

```bash
uname -r
nvidia-smi
cat /sys/devices/system/cpu/vulnerabilities/spec_rstack_overflow
cat /sys/devices/system/cpu/vulnerabilities/spectre_v2
journalctl -k -b --no-pager |
    grep -Ei 'NVRM|Xid|unpatched return thunk|warn_thunk|BUG:|Oops|Call Trace|GPU.*(hang|reset)'
```

   O estado global das mitigações não certifica individualmente o módulo. Ausência de mensagens também não demonstra segurança.
8. Fazer comparação A/B sob as mesmas condições: FPS médio, 1% lows, frametime p95/p99, consumo/temperatura, CPU e GPU, estabilidade e testes repetidos; não presumir ganho de desempenho nem perda zero. Aprovar somente com avaliação de segurança e sem regressões relevantes. Registrar resultados, patch e decisão final.

## 8. Próximas tarefas do projeto (independentes desta correção)

- Incorporar configuração de hardware e patch Zen 3 ao repositório e migrar a receita K3 para 7.3.7, mantendo K0/K1/K2 intactos.
- Atualizar referências ativas do NVIDIA para 620.85.02, keyword e política de licença apropriadas; manter módulos e userspace da mesma versão. Não alterar scripts históricos sem necessidade.
- Incluir `bc` nas dependências do host e verificação de preflight, conforme falha já corrigida. Documentar NTP/systemd-timesyncd e fuso horário.
- Ajustar a validação de configuração para opções `n` e opções ausentes por dependência; conferir a identificação gerada do kernel depois da sincronização Kbuild.
- Preservar `-j14`, `emerge --jobs=1`, snapshot e política de recompilação integral previamente definidos. Atualizar e testar scripts, commit, checkout limpo, `make check`, preflight, rootfs, packages, kernel, stage4, ISO, testes e release candidata conforme `INSTRUCOES-PABLO.md`.
- Manter a pendência RETHUNK visível durante QA; não classificar a imagem experimental como release final aprovada.

## 9. Limites do registro

O diagnóstico foi realizado com os logs e saídas do terminal fornecidos pelo usuário, não com acesso direto à workstation. Nenhuma alteração na árvore NVIDIA, no kernel em execução ou no repositório foi feita por esta investigação. A segurança e a performance em execução continuam sem validação. Este arquivo é uma nota de engenharia para inclusão manual no projeto, não um patch.
