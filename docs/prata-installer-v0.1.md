# Prata Installer v0.1

## Entregas

| Versão | Escopo |
| --- | --- |
| **v0.1 · concluída em 05/12/2026** | PoC visual aprovada, com dados simulados e prévia da configuração inicial. Validada no snapshot Gentoo e no Plasma Wayland da Testing VM. As 56 referências oficiais foram preservadas. |
| **v0.2** | Instalador funcional em disco dedicado vazio, com Engine, autorização e reutilização do executor Bash. Depende da aprovação explícita da experiência gráfica. |
| **v0.3** | Ambiente live e integração com a ISO Full. Validação offline e regressão da Core e da Recovery. |
| **v1.0** | Prata Setup, criação da conta local no primeiro boot, integração definitiva com SDDM, refinamento e estabilização. |

A criação da conta durante a instalação é uma alternativa temporária para builds internos caso SDDM bloqueie a integração. O objetivo da v1.0 é criar a conta local no primeiro boot.

## Baseline

A implementação parte do commit `dd39e0c` e do snapshot Gentoo fixado em `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`. O QA da Core documenta instalação offline em VMDK vazio, boot UEFI com K1 e login no Plasma. A Recovery tem boot independente registrado. Os SHA-256 das duas ISOs locais conferem com `artifacts/iso/SHA256SUMS`. A v0.1 é construída separadamente das mídias.

O manifesto Gentoo registra Qt 6.11.3 e Kirigami 6.31.0. A rodada da PoC usa Ubuntu 26.04 no WSL2, Qt 6.10.2, Kirigami 6.24.0 e GCC 15.2.0. O ambiente de produção continua sujeito a validação na Builder e na Testing VM.

- [Baseline de ISO Core e Recovery](fase-13-stage4-iso-core.md)
- [QA VMware](fase-13-qa-vmware-setup.md)
- [Cadeia de ferramentas e pacotes Gentoo](../manifests/fase-13-stage4-packages.txt)

## Executar a PoC

Dependências de build e runtime no Linux: CMake, Ninja, compilador C++23, Qt 6.8 ou superior com Qt Quick, Qt Quick Controls, Qt Quick Layouts e SVG, e o módulo QML do Kirigami. Qt Quick Test é necessário para os testes. A tipografia usa Noto Sans quando disponível. O C++ carrega os módulos e a opção de prévia. Os estados e eventos simulados ficam no módulo QML, sem acesso ao inventário físico ou ao instalador CLI.

A partir da raiz deste repositório, em um shell Linux:

```sh
cmake -S apps/prata-installer -B "$HOME/prata-installer-v01" -G Ninja
cmake --build "$HOME/prata-installer-v01"
"$HOME/prata-installer-v01/Prata/Installer/prata-installer"
"$HOME/prata-installer-v01/Prata/Installer/prata-installer" --setup
```

Em **Opções**, alterne entre aparência do sistema, clara ou escura, redução de movimento e os cenários de armazenamento. Para percorrer a revisão, use o final do identificador exibido no disco simulado. Na prévia do Setup, use dados fictícios. **Simular reinício** e **Ir para o login** encerram apenas a janela.

## Verificação

```sh
# Qt Quick por software, sem compositor
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
  ctest --test-dir "$HOME/prata-installer-v01" -V

# Qt Quick por software em Wayland, a 150%
QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software QT_SCALE_FACTOR=1.5 \
  ctest --test-dir "$HOME/prata-installer-v01" -V

# Exemplo de OpenGL acelerado no WSLg
GALLIUM_DRIVER=d3d12 QT_QPA_PLATFORM=xcb QT_XCB_GL_INTEGRATION=xcb_glx \
  QSG_RHI_BACKEND=opengl QSG_INFO=1 ctest --test-dir "$HOME/prata-installer-v01" -V

# Capturas em PNG, geradas pelo mesmo código QML do aplicativo
mkdir -p artifacts/prata-installer-v0.1/capturas
PRATA_CAPTURE_DIR="$(realpath artifacts/prata-installer-v0.1/capturas)" \
  QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software \
  ctest --test-dir "$HOME/prata-installer-v01" -V
```

A suíte cobre seleção via teclado, rejeição de mídia live e discos indisponíveis, validação e invalidação da confirmação, cancelamento, falha, interrupção, reconexão, progresso indeterminado, acessibilidade de campos em foco, formulário de conta e layout em 360 × 300, 640 × 360 e 960 × 640 unidades lógicas. As capturas registram o conteúdo do aplicativo, sem a moldura externa do compositor.

| Rodada no WSLg | Resultado do Qt Test |
| --- | --- |
| Software offscreen, incluindo captura | 16 aprovados e 0 falhas |
| Wayland por software a 150% | 15 aprovados e 0 falhas |
| OpenGL 4.6 via Mesa/D3D12 na RTX 5060 Ti | 15 aprovados e 0 falhas |

O Qt Test inclui a abertura e o encerramento da suíte na contagem. A geração de PNG foi executada apenas na rodada por software offscreen. O catálogo contém 50 PNGs, incluindo as nove telas do Installer, as seis telas da prévia do Setup, os estados simulados e uma amostra do layout compacto, em ambos os temas.

## Bugs identificados e corrigidos na PoC

- Um ciclo de tipos entre a janela e as páginas impedia a inicialização do QML compilado.
- O cálculo da altura da área de rolagem realimentava o layout. A altura agora parte do conteúdo da página.
- O foco por teclado podia chegar a campos fora da área visível no layout compacto. A rolagem acompanha o foco depois do ajuste do layout. A seleção de disco aceita setas e pula opções inelegíveis.
- Ícones dependentes do tema do host podiam desaparecer. Os ícones agora vêm com o aplicativo em SVG e têm cor legível nos dois temas.
- A verificação de geometria no OpenGL podia ler o layout antes de a nova dimensão ser aplicada. O teste aguarda o ajuste antes de medir o rodapé.

## Limites da validação

Compatibilidade, inventário, progresso, rede, layout de teclado, criação de conta e reinício são demonstrações. Os avisos legais são ilustrativos. O formulário simulado usa credenciais em memória durante a página. A v0.1 não inclui serviço privilegiado, D-Bus, Polkit, instalação de mídia, política de conta definitiva ou integração SDDM.

A aprovação visual precede a execução real. A validação em KDE Plasma/KWin Wayland no Gentoo, em VMware e QEMU, com leitor de tela e na matriz completa de monitores e escalas, segue para as próximas etapas. A aceleração observada pelo WSLg usa D3D12 via Mesa e cobre o caminho acelerado do Qt Quick nesse ambiente.

## Fechamento visual e referências de teste

A rodada final preserva a composição aprovada da segunda iteração. Os títulos usam Semibold, as divisórias entre regiões são de 1 unidade lógica e os ícones metálicos distinguem SSD NVMe, SSD SATA, HDD SATA e USB. Os estados de formulário comunicam problemas por texto e pela borda do campo. O foco permanece visível junto ao erro. A transição é um fade de 135 ms, suprimido com redução de movimento.

As [imagens de referência e o procedimento de comparação](../apps/prata-installer/tests/golden/README.md) ficam junto à suíte Qt Quick Test. A comparação de pixels usa o renderizador de software a 100%. As rodadas de Wayland a 150% e OpenGL verificam a geometria, os estados, o teclado e as transições.

As 56 referências passaram na nova captura por software. O Qt Test registrou 18 aprovações nessa rodada e 17 em cada rodada gráfica no WSLg, sem falhas. Uma cópia alterada de uma imagem de referência foi rejeitada pelo comparador. Os PNGs de referência foram preservados durante os testes.

## Validação de encerramento · 05/12/2026

| Critério | Resultado |
| --- | --- |
| Formulário a 640 × 360 | Teste de Tab e Shift+Tab pelos quatro campos, em claro/pt-BR e escuro/en. Confere se o campo focado entra por inteiro na área rolável, lê seu nome, papel, estado editável e foco pela API de acessibilidade do Qt, verifica o estado protegido das senhas e confirma que a divergência de senha aparece na descrição acessível. |
| Correções de acessibilidade | O teste revelou que o estado editável precisava ser explícito e que a inicialização dos campos protegidos podia limpar seus nomes acessíveis. Os campos anunciam estado editável, foco, nome e erro. As correções preservaram todos os pixels da referência oficial. |
| Compilação na Builder | Build Release com GCC 16.2.1, Qt 6.11.3 e Kirigami 6.31.0, dentro do rootfs Gentoo do snapshot `c85da85ad85f1c2ddbb98dfa60f2ec3607fe844c`. Qt Quick por software offscreen passou com 19 aprovações e gerou 56 capturas. |
| Tipografia do PrataOS | A Builder e a Testing selecionaram Noto Sans Semibold. A fonte foi confirmada pelo Fontconfig e inspecionada nas capturas do Gentoo, inclusive nas telas de conta, seleção de disco e boas-vindas. |
| Sessão real na Testing | Plasma/KWin 6.7.6, sessão KDE Wayland ativa no `seat0`. O Installer e a prévia do Setup abriram com os binários compilados na Builder. A suíte passou com 19 aprovações em cada renderizador e capturou 56 imagens por rodada. |
| Renderização | O Qt carregou o backend por software na primeira rodada. Na segunda, Qt e KWin confirmaram OpenGL sobre VMware SVGA3D com Mesa 26.2.7. São evidências da GPU virtual da Testing. |
| Referência oficial | A rodada reproduzível no WSL2 registrou 19 aprovações e 56 de 56 imagens idênticas pixel a pixel. Os 56 PNGs oficiais também conferem byte a byte com o ZIP aprovado. |

A contagem inclui a abertura e o encerramento da suíte Qt Quick Test. Os logs e as capturas da rodada estão em `artifacts/prata-installer-v0.1-gentoo/`. O login automático foi temporário em uma conta de QA preexistente. A configuração foi removida, a Testing foi desligada e a opção temporária de 3D foi restaurada após a validação.

A tolerância da referência oficial é específica ao ambiente de captura WSL. A comparação do Gentoo offscreen com o WSL calculou de 0,40% a 3,03% de pixels diferentes, acima do limite de 0,1%, com diferenças de tipografia e rasterização. As 56 dimensões corresponderam. A revisão visual no Gentoo foi complementada pela regressão funcional e de geometria em ambos os renderizadores. Na captura da conta compacta em sessão real, o conteúdo aparece em uma posição mais baixa da rolagem. O teste de Tab e Shift+Tab verificou que cada campo fica inteiramente visível quando recebe foco. As capturas Gentoo servem como evidência da validação, enquanto a comparação oficial continua usando os mesmos PNGs aprovados.

Leitura com leitor de tela, hardware físico, NVIDIA nativo e outras implementações de virtualização continuam fora da cobertura desta rodada. A interface visual fica congelada como referência da v0.1. Mudanças nas próximas etapas exigem correção de bug, de acessibilidade ou uma necessidade funcional demonstrável.

## Preparação da v0.2

A primeira entrega e as verificações em andamento estão registradas no [documento da v0.2](prata-installer-v0.2.md).

1. Começar na Testing VM com inventário somente leitura. Expor a identidade persistente, a capacidade, a elegibilidade e o motivo de recusa. Reaproveitar as regras de `storage-layout.sh` e acrescentar a identificação do dispositivo que sustenta a mídia live, inclusive quando houver camadas de dispositivo intermediárias.
2. Implementar `Prepare` e o teste de autorização com um executor de teste. A confirmação fica ligada ao plano apresentado, ao chamador e à identidade do disco. Troca de dispositivo, alteração do plano, mídia inválida e perda de autorização devem invalidar o início da tarefa. Verificar o agente Polkit na sessão live prevista para a Full.
3. Adaptar a entrada do executor compartilhado. A CLI atual pede credenciais e confirmação em terminal. A integração gráfica precisa de entradas estritas, canal protegido para credenciais e eventos próprios, sem ler a saída humana da CLI para inferir o estado da tarefa. A CLI continua com sua interface.
4. Antes do primeiro teste com gravação, demonstrar que o Engine preserva o bloqueio da CLI Core desde a revalidação do destino até o fim do deploy e da limpeza. Validar também a autenticidade do manifesto usado na integração.
5. Validar a primeira execução real somente em VMDKs descartáveis, com casos de disco vazio dedicado, alvo ocupado, alvo substituído após revisão, payload corrompido e interrupção. Confirmar ausência de gravação nos casos negados e executar a regressão da CLI Core e da Recovery.

A criação de conta durante a instalação fica como contingência para builds internos se o SDDM bloquear o teste. O fluxo definitivo permanece no Prata Setup, no primeiro boot. O executor e as imagens do PrataOS ficam fora da entrega visual.
