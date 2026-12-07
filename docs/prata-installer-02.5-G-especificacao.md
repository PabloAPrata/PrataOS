# Prata Installer v0.2 — Especificação técnica 02.5-G
## Transporte de credenciais Qt → Engine → executor

**Estado:** especificação de arquitetura aprovada para preparação.  
**Implementação:** condicionada ao encerramento formal da 02.4-N.  
**Baseline de código conhecida:** commit `7260041`, acrescido dos patches locais 02.5-C, D, E e F, cuja presença no checkout deve ser confirmada antes de qualquer alteração.  
**Escopo:** contrato D-Bus, formato do `memfd`, ciclo de vida dos descritores e critérios de teste.  
**Não autoriza:** instalação real, formatação de disco, alteração do payload Core/Full ou uso da confiança QA como confiança oficial.

---

## 1. Precedência e dependências

Este documento detalha a preparação técnica da 02.5-G. Não substitui nem altera os IDs, critérios de aceite ou dependências de `docs/prata-installer-v0.2.md`.

A documentação normativa consultada ainda registra 02.4-J, 02.4-K, 02.4-L, 02.4-M e 02.4-N como pendentes. A 02.4-N exige os três resultados Polkit distintos, plano consumido e zero gravações em cada cenário, além da consolidação de logs, hashes e atualização do `ROADMAP.md`. Portanto:

- A especificação pode ser revisada e preparada agora.
- A implementação da rota privilegiada `StartInstall` não deve ser habilitada antes do encerramento formal da 02.4-N.
- A confiança QA da 02.4 não substitui a confiança oficial bloqueada em 02.3.
- A instalação real continua reservada aos checkpoints de homologação próprios, com VMDK novo e dedicado.

## 2. Objetivos

1. Preservar integralmente `Prepare` e `StartTest`.
2. Criar uma rota de preparação e uma rota de instalação distintas.
3. Transportar somente as duas senhas por Unix FD passing D-Bus (`h`).
4. Usar um `memfd` selado como recipiente temporário das credenciais.
5. Fazer o Engine validar o descritor e encaminhar as credenciais ao executor Bash por pipe privado.
6. Não expor senhas em argumentos, ambiente, logs, eventos ou corpo textual D-Bus.
7. Manter plano de uso único, remetente D-Bus, expiração de 120 segundos e revalidação integral do destino.
8. Permitir testes de ponta a ponta com credenciais fictícias e executor substituto, sem gravação real.

## 3. Contratos D-Bus

Interface: `org.prataos.Installer1`.

### 3.1 Métodos existentes — preservar

| Método | Contrato funcional | Ação Polkit |
|---|---|---|
| `GetInventory` | Inventário somente leitura | Nenhuma |
| `Prepare` | Cria plano exclusivamente de simulação | Nenhuma |
| `StartTest` | Consome plano de simulação e executa somente pré-voo | `org.prataos.installer.simulate` |

Não alterar a assinatura, o significado, o retorno ou os testes de `Prepare` e `StartTest`. `StartTest` nunca chama `--execute-plan-v1`, nunca recebe credenciais e nunca solicita a ação `write`.

### 3.2 Novos métodos — aditivos

**`PrepareInstall(device_id, expected_size_bytes, hostname, user)`**

- Entrada `stss`: destino e capacidade, mais hostname e nome da conta local não secretos; validar e vincular ao plano Write. As senhas permanecem exclusivamente no memfd.
- Retorno: exatamente a mesma estrutura de revisão usada por `Prepare`.
- Cria um plano com finalidade imutável `Write`.
- A confirmação exibida é `FORMATAR <persistent-id> <size-bytes>`.
- Não solicita Polkit e não inicia processo.
- Preparar outro plano para o mesmo remetente invalida o anterior, conforme a regra existente de um plano por remetente.

**`StartInstall(plan_id, confirmation, allow_interaction, credentials_fd)`**

Assinatura D-Bus proposta: `s s b h` (`ssbh`).

- `plan_id`: identificador do plano `Write`.
- `confirmation`: frase exata apresentada por `PrepareInstall`.
- `allow_interaction`: opção de interação Polkit, compatível com o padrão já usado por `StartTest`.
- `credentials_fd`: descritor Unix (`h`) que referencia o `memfd` selado.
- Retorno inicial: `operation_id` (`s`), emitido somente depois que a autorização, pré-voo, revalidação e criação do processo tiverem sido aceitos.

O identificador de operação prepara a integração da 02.6. A publicação de fases, sinais e resultado final permanece no escopo normativo da 02.6; esta especificação não antecipa nem substitui seus critérios.

O remetente é obtido do cabeçalho real da mensagem D-Bus (nome único da conexão). Nunca aceitar um nome de remetente fornecido como argumento pelo cliente.

O Engine iniciado em modo `--session` deve rejeitar `PrepareInstall` e `StartInstall`. A rota de gravação só existe no serviço autorizado do barramento de sistema.

### 3.3 Separação de planos

- `Prepare` cria somente `Action::Simulate`.
- `PrepareInstall` cria somente `Action::Write`.
- `StartTest` aceita somente `Action::Simulate`.
- `StartInstall` aceita somente `Action::Write`.
- A finalidade é armazenada no plano no momento da criação e não pode ser alterada.
- Não existe operação de conversão de plano.
- Um plano é vinculado ao nome único do remetente, ao destino e à finalidade.
- Expiração: 120 segundos.
- Um plano só pode ser reivindicado uma vez.
- Uma tentativa que alcança a autorização Polkit consome o plano, inclusive em recusa ou cancelamento.
- Falha, recusa ou cancelamento exigem novo plano para nova tentativa.

O plano deve preservar o snapshot do destino: identificador persistente, caminho de kernel informativo, modelo, capacidade em bytes e `diskseq`. A igualdade usada na revalidação deve comparar todos os campos relevantes, não somente o nome persistente.

## 4. Formato binário do memfd

O `memfd` transporta **somente as duas senhas**. A confirmação `FORMATAR ...` permanece argumento textual do método D-Bus e é validada contra o plano. O Engine também a encaminha como primeiro registro ao executor, conforme o contrato Bash existente.

### 4.1 Cabeçalho v1

Formato binário little-endian, sem padding:

| Offset | Tamanho | Campo | Valor/regra |
|---:|---:|---|---|
| 0 | 4 | `magic` | ASCII `PRCR` |
| 4 | 2 | `version` | `1` |
| 6 | 2 | `flags` | `0`; outros valores rejeitados |
| 8 | 4 | `user_password_len` | 1 a 1024 bytes |
| 12 | 4 | `root_password_len` | 1 a 1024 bytes |
| 16 | variável | `user_password` | bytes UTF-8 |
| `16 + user_password_len` | variável | `root_password` | bytes UTF-8 |

Tamanho total exato: `16 + user_password_len + root_password_len`.  
Tamanho máximo: `2064` bytes.

Regras dos campos:

- UTF-8 válido.
- Não vazios.
- Máximo de 1024 bytes por senha, medidos em bytes UTF-8, não em caracteres.
- Rejeitar NUL e caracteres ASCII de controle, preservando a validação já introduzida no launcher 02.5-E.
- Preservar a regra existente dos testes 02.5-E que rejeita senhas idênticas, salvo revisão explícita do contrato do executor.
- Rejeitar conteúdo truncado, comprimentos inconsistentes, bytes excedentes, versão desconhecida e flags não nulas.
- Nunca implementar `Debug`, `Display`, serialização de diagnóstico ou formatação de segredo para esses buffers.

## 5. Criação e selagem no Qt

1. Verificar `QDBusConnection::UnixFileDescriptorPassing` antes de tentar a chamada. Se a capacidade não estiver disponível, falhar de forma fechada e informar que o transporte seguro não está disponível.
2. Criar o arquivo com `memfd_create` usando `MFD_CLOEXEC | MFD_ALLOW_SEALING`.
3. Aplicar permissões restritivas ao descritor, quando suportado (`fchmod` para `0600`).
4. Escrever o cabeçalho e os dois campos em UTF-8. Não usar `mmap` compartilhado gravável.
5. Aplicar, nesta ordem, os selos:
   - `F_SEAL_WRITE`
   - `F_SEAL_GROW`
   - `F_SEAL_SHRINK`
   - `F_SEAL_SEAL`
6. Se qualquer operação falhar, fechar o descritor e abortar sem chamar `StartInstall`.
7. Criar `QDBusUnixFileDescriptor` a partir do descritor. A classe Qt duplica o descritor de entrada; portanto, o código deve administrar e fechar tanto o descritor original quanto o descritor mantido pelo wrapper, sem fechar manualmente o descritor interno do wrapper.
8. Enviar o FD por `StartInstall`. O conteúdo das senhas não deve ser convertido em argumento textual D-Bus, propriedade, sinal, log ou variável de ambiente.
9. Após a chamada, destruir o wrapper e fechar o descritor original. Limpar os campos de entrada e os buffers C++ próprios com primitiva de limpeza não eliminável pelo compilador, minimizando cópias.

As senhas não devem ser persistidas em `QSettings`, modelos QML, propriedades de longa duração, sinais ou logs. A implementação deve minimizar a exposição a cópias em `QString`/JavaScript e documentar qualquer limite de limpeza imposto pelo runtime Qt/QML.

## 6. Validação e leitura no Engine Rust

Ao receber o FD:

1. Exigir suporte a Unix FD passing na conexão.
2. Receber o descritor como tipo de FD com propriedade/vida útil explícita. A baseline fixa `zbus 5.19.0` e `zvariant 5.15.1`; `zvariant::OwnedFd` é o candidato disponível nessa versão. Confirmar o caminho de importação e a desserialização com um teste de compilação no projeto, sem atualizar `zbus` para 6.x.
3. Garantir `FD_CLOEXEC` no descritor recebido.
4. Exigir arquivo regular e tamanho entre 18 e 2064 bytes.
5. Consultar `F_GET_SEALS` e exigir todos os selos `F_SEAL_WRITE | F_SEAL_GROW | F_SEAL_SHRINK | F_SEAL_SEAL`. Se algum faltar, rejeitar.
6. Ler por `pread` a partir do offset zero; não depender nem alterar o offset compartilhado do descritor.
7. Validar magic, versão, flags, comprimentos, tamanho total exato, UTF-8, NUL, caracteres de controle e regra de senhas distintas.
8. Não confiar em nome de arquivo, caminho `/proc/self/fd`, tamanho informado pelo cliente ou metadados textuais como prova de selagem.
9. Fechar o FD original assim que o conteúdo validado tiver sido copiado para buffers temporários protegidos.
10. Usar buffers com limpeza explícita em `Drop` (preferencialmente `Zeroizing<Vec<u8>>` da crate `zeroize`, se já presente ou após revisão explícita da dependência). Não registrar os buffers nem incluí-los em erros.
11. Se qualquer validação falhar, fechar o FD, descartar os buffers e não iniciar o executor.

Os selos fornecem imutabilidade do conteúdo/tamanho após a selagem; não fornecem criptografia nem confidencialidade. O memfd não deve ser descrito como canal criptografado. A política do sistema deve considerar o risco de paginação para swap e dumps de processo.

## 7. Sequência de `StartInstall`

1. Confirmar modo de serviço `--system`.
2. Obter o nome único do remetente pelo cabeçalho D-Bus.
3. Verificar o plano `Write`, remetente, ID, validade, finalidade e confirmação exata.
4. Validar metadados, tamanho e selos do FD; ler e validar apenas o cabeçalho/comprimentos antes da autorização, mantendo o conteúdo das senhas sem cópia em memória Rust enquanto o diálogo Polkit estiver aberto.
5. Reivindicar atomicamente o plano `Write`; impedir qualquer segunda tentativa concorrente. A partir da reivindicação, o plano não pode ser reutilizado.
6. Solicitar `org.prataos.installer.write` ao Polkit, passando a identidade real do remetente (`system-bus-name`) e respeitando `allow_interaction`.
7. Em recusa ou cancelamento: não executar preflight pós-autorização, não iniciar processo, fechar FD e devolver o resultado/erro distinto conforme o contrato de autorização existente.
8. Após aprovação, ler e validar integralmente as credenciais do memfd.
9. Executar a pré-verificação autenticada existente e obter o digest verificado do manifesto.
10. Reconsultar o destino e comparar o snapshot completo com o plano: ID persistente, capacidade, `diskseq` e demais campos relevantes.
11. Criar o comando do executor somente a partir de caminhos fixos e argumentos tipados/validados. Não aceitar caminho de script, shell command, perfil, hash ou destino arbitrário fornecido diretamente pelo cliente.
12. Iniciar o executor com `--execute-plan-v1`, usando o contrato de argumentos existente. O FD do memfd não pode ser herdado pelo filho.
13. Encaminhar ao `stdin` do executor exatamente três registros NUL, nesta ordem:
    - `FORMATAR <persistent-id> <size-bytes>`
    - senha da conta local
    - senha de root
14. Fechar o pipe imediatamente após o terceiro registro e descartar/limpar os buffers temporários.
15. Manter o lock compartilhado já usado pelo executor Bash durante a operação. Não criar um segundo lock com caminho diferente nem enfraquecer o lock existente.
16. Monitorar stdout pelo leitor `PRATA_EXECUTOR_V1`. `done` mais exit code zero é o único sucesso. EOF sem terminal, perda do serviço ou divergência entre evento e exit code é resultado indeterminado.
17. Não repetir automaticamente uma operação de escrita após falha ou resultado indeterminado.

### 7.1 Diagnósticos

O executor já separa eventos estruturados em stdout e diagnósticos em stderr. O launcher não deve descartar silenciosamente stderr nem copiá-lo sem limite para o journal. Deve consumir stderr em paralelo, aplicar limite de tamanho e garantir que nenhum segredo seja propagado. Mensagens públicas devem ser sanitizadas; credenciais nunca podem aparecer em eventos ou logs.

### 7.2 Exclusividade e ciclo de vida

- O controlador Rust impede duas execuções simultâneas dentro do Engine.
- O lock compartilhado existente no executor continua sendo a proteção autoritativa contra concorrência com outras entradas do instalador.
- O descritor do memfd é `CLOEXEC` e não é passado ao Bash.
- O Bash recebe somente o pipe de stdin e os argumentos não secretos estritamente necessários.
- A perda do cliente depois que o processo foi iniciado não pode causar uma segunda execução nem permitir que outro remetente assuma o controle da operação.
- Reinício ou falha do Engine não pode ser interpretado como sucesso. A operação deve ser reportada como indeterminada até que exista evidência terminal válida.
- O comportamento de cancelamento após o início da escrita deve seguir o contrato de interrupção e recuperação da 02.10; não inventar cancelamento seguro por simples encerramento do cliente.

## 8. Tratamento de erros

| Condição | Comportamento obrigatório |
|---|---|
| FD inválido ou sem suporte | Rejeitar antes de Polkit; não iniciar processo |
| FD não selado ou selos incompletos | Rejeitar; não iniciar processo |
| Arquivo não regular, tamanho excessivo ou truncado | Rejeitar; não iniciar processo |
| Magic/versão/flags/comprimentos inválidos | Rejeitar; não iniciar processo |
| Senha inválida ou excedente | Rejeitar; não iniciar processo |
| Plano de simulação enviado a `StartInstall` | Rejeitar; não iniciar processo |
| Plano de gravação enviado a `StartTest` | Rejeitar; não iniciar processo |
| Remetente diferente | Rejeitar; não iniciar processo |
| Plano expirado ou consumido | Rejeitar; não iniciar processo |
| Confirmação incorreta | Rejeitar; não iniciar processo |
| Polkit negado | Nenhum preflight pós-autorização ou executor |
| Polkit cancelado pelo diálogo | Nenhum preflight pós-autorização ou executor |
| Preflight, assinatura ou revalidação falha | Nenhum executor |
| Executor não inicia | Resultado de falha; lock/estado liberados conforme contrato |
| EOF sem evento terminal | Resultado indeterminado, nunca sucesso |
| Evento `done` com exit code diferente de zero | Resultado indeterminado/falha inconsistente |
| Perda do serviço | Nunca anunciar sucesso nem repetir automaticamente |

## 9. Testes de aceitação da 02.5-G

Todos os testes usam credenciais fictícias, barramento descartável, Polkit simulado e executor substituto. Nenhum teste pode chamar o executor de produção ou gravar em disco.

1. Qt cria memfd v1, escreve duas credenciais fictícias e aplica os quatro selos.
2. Qt detecta ausência de FD passing e falha de forma fechada.
3. Engine recebe o FD pelo D-Bus e verifica `FD_CLOEXEC`.
4. Engine aceita um memfd válido e lê os campos por `pread` sem depender do offset atual.
5. Engine rejeita FD inválido, não regular, sem selos, com selos incompletos ou tamanho excessivo.
6. Engine rejeita magic, versão, flags, comprimentos, UTF-8 ou conteúdo malformados.
7. Engine rejeita dados truncados e bytes excedentes.
8. `Prepare` + `StartTest` continuam somente simulação e não consultam `write`.
9. `PrepareInstall` + `StartInstall` aceitam apenas plano `Write`.
10. Tentativas cruzadas entre plano `Simulate` e `Write` são rejeitadas.
11. Plano de outro remetente, expirado, consumido ou substituído não inicia executor.
12. Confirmação diferente de `FORMATAR <id> <bytes>` não inicia executor.
13. Polkit negado e cancelado não iniciam executor.
14. Polkit aprovado permite exatamente um lançamento do executor substituto.
15. O executor substituto recebe exatamente três registros NUL na ordem definida.
16. Senhas não aparecem em argv, ambiente, stdout, stderr, journal, eventos ou mensagens de erro.
17. O filho não herda o FD do memfd.
18. FD e buffers são liberados em sucesso e em todos os caminhos de erro.
19. Duas tentativas concorrentes não produzem dois processos.
20. Alteração de ID, capacidade ou `diskseq` entre autorização, preflight e lançamento impede a execução.
21. Evento terminal ausente, saída não zero ou divergência nunca produzem sucesso.
22. Todos os testes confirmam zero chamadas a ferramentas de gravação e zero alterações no destino.

## 10. Dependências e implementação

Antes de escrever o código:

- O snapshot recebido fixa `zbus 5.19.0`, `zvariant 5.15.1`, `libc 0.2.191` e `rustix 1.1.6` no `Cargo.lock`. `zeroize` não aparece no lockfile. `libc` e `rustix` são transitivas na baseline; não podem ser usadas diretamente sem declará-las como dependência do pacote.
- O XML atual define `Prepare(s,t) -> (ssstutass)` e `StartTest(s,s,b) -> s`. `PrepareInstall(s,t,s,s) -> (ssstutass)` e `StartInstall(s,s,b,h) -> s` são adições propostas; não alterar as assinaturas existentes.
- Confirmar as versões reais de Qt no projeto gráfico e que o serviço do sistema e o daemon D-Bus negociam FD passing.
- Não adicionar dependência Rust sem verificar se já existe no lockfile e justificar a mudança. Para limpeza de memória, decidir explicitamente entre adicionar `zeroize` como dependência direta ou usar uma primitiva não eliminável do libc, após revisão do custo e da API. Não presumir que `zeroize` já está disponível.
- O Engine usa Tokio `current_thread`; execução bloqueante do launcher, leitura de pipes e espera do processo devem ficar fora do executor assíncrono (por exemplo, em `tokio::task::spawn_blocking`) ou exigir uma alteração deliberada e testada da estratégia de runtime.
- Não alterar o contrato Bash `--execute-plan-v1`, o protocolo de eventos, as 56 golden screenshots ou a política Polkit existente sem necessidade demonstrada.
- Preservar os patches 02.5-C/D/E/F já aplicados e seus testes; não reaplicar patches sobre arquivos já modificados.

Ordem sugerida de implementação, após a liberação formal da 02.4:

1. Testes unitários do parser binário e da validação de selos.
2. Construtor Qt do memfd e teste de FD passing em barramento privado.
3. Recepção/validação do FD em Rust.
4. Integração com o pipe privado e executor substituto.
5. Integração do plano `Write`, `PrepareInstall` e autorização Polkit `write`.
6. Testes de falhas, concorrência, vazamento e ciclo de vida.
7. Revisão do contrato XML e documentação para a 02.6.

## 11. Referências técnicas

- D-Bus Specification — `UNIX_FD` (`h`) e transporte fora de banda: https://dbus.freedesktop.org/doc/dbus-specification.html
- Qt 6 — `QDBusUnixFileDescriptor`: https://doc.qt.io/qt-6/qdbusunixfiledescriptor.html
- Qt 6 — capacidades da conexão D-Bus: https://doc.qt.io/qt-6/qdbusconnection.html
- Linux man-pages — `memfd_create(2)` e file seals: https://man7.org/linux/man-pages/man2/memfd_create.2.html
- zbus — tipo de FD e resolução pelo FD list: https://docs.rs/zbus/latest/zbus/wire/enum.Fd.html

**Critério para considerar a especificação pronta para implementação:** assinatura D-Bus conferida contra o XML real, versão das crates confirmada no lockfile, formato binário aprovado e dependência 02.4-N formalmente encerrada.

## Registro de liberação da implementação — 06/12/2026

A precondição de encerramento formal da 02.4-N está satisfeita por decisão expressa do responsável pelo projeto.

A implementação da especificação 02.5-G está liberada.

A ordem de desenvolvimento permanece:

1. Parser binário PRCR v1 e testes de validação.
2. Construtor Qt do memfd e testes de FD passing.
3. Recepção e validação do descritor no Engine Rust.
4. Integração com pipe privado e executor substituto.
5. Integração controlada dos planos Write e autorização Polkit.
6. Testes de concorrência, falhas e ciclo de vida.

Esta liberação não autoriza instalação real, formatação ou gravação em dispositivos.

## 02.5-G — encerramento do escopo QA e transição para 02.6

**Estado atual:** 02.4-N permanece encerrada. 02.5-G encerrada no escopo de
transporte e executor substituto em barramento privado. Próxima frente de
implementação: 02.6. O aceite integral da rota de produção de 02.5 e a
homologação real não são declarados por este registro.

- Regressão anterior: 54 testes unitários e 3 D-Bus aprovados, sem falhas.
- Regressão de fechamento: 54 unitários e 4 D-Bus aprovados (58 no total);
  `cargo check --locked` e `git diff --check` aprovados. Avisos de código
  ainda não conectado à produção são esperados nesta configuração.
- Contrato QA: `PrepareInstall(stss) -> (ssstutass)` e
  `StartInstall(ssbh) -> s`. Hostname e usuário integram o plano; as duas
  senhas permanecem em PRCR v1. Retorno de StartInstall é aceitação, não sucesso.
- Introspecção real do serviço de teste confere com o XML QA; modo session
  recusa ambos os métodos Write sem alcançar Polkit nem executor.
- XML de produção, política D-Bus/Polkit, scripts Bash e UI permanecem intactos.
  A rota real não é acessível: não foi realizada instalação ou formatação.
- Isolamento de descritores, concorrência, revalidação, stderr limitado e
  resultados terminais foram exercitados com fixtures. Isso não substitui
  contadores de escrita de um disco real, o teste Gentoo isolado ou a auditoria
  de confiança oficial 02.3. O teste Gentoo continua ignorado neste WSL2.
- Evidências locais: `artifacts/qa/02.5-G/regressao-20261206T183528241522Z.log` e `artifacts/qa/02.5-G/sha256-20261206T183528241522Z.txt`.

02.6 deve expor fases e um único resultado terminal, por operação e remetente,
sem confundir aceitação com sucesso. Definir consulta de estado para cobrir
corrida entre resposta e eventos, isolamento entre clientes e perda de serviço.
Não introduzir cancelamento destrutivo nesta etapa; a homologação de interrupção
permanece na 02.10. A integração produtiva precisa ser concluída antes de 02.8;
03.1–03.6 e D01–D04 permanecem gates da Full física. Os critérios normativos
originais continuam válidos; este registro atualiza apenas o estado operacional.
