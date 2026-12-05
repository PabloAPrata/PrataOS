# Referências visuais da v0.1

As 56 imagens PNG registram a composição aprovada com o refinamento final. Incluem todas as páginas do Installer e da prévia do Setup, telas compactas, estados de instalação e erros de formulário nos dois temas.

Referência gerada em Ubuntu 26.04 no WSL2, Qt 6.10.2, Kirigami 6.24.0, Qt Quick Controls Basic, Noto Sans, pt-BR, escala 100% e renderizador de software offscreen. Os títulos pedem Semibold. A Noto Sans instalada nessa rodada oferece Regular e Bold, e o ambiente aproxima o peso solicitado. A suíte fixa os dados e reduz o movimento para estabilizar as capturas.

A partir da raiz do repositório, após compilar a suíte:

```sh
mkdir -p artifacts/prata-installer-regressao
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_SCALE_FACTOR=1 \
  PRATA_GOLDEN_DIR="$(realpath apps/prata-installer/tests/golden)" \
  PRATA_CAPTURE_DIR="$(realpath artifacts/prata-installer-regressao)" \
  ctest --test-dir "$HOME/prata-installer-v01" --output-on-failure
```

A comparação exige a resolução de referência. Um pixel conta como alterado se pelo menos um canal RGB diferir mais de 12 níveis. A execução falha quando a diferença supera 0,1% dos pixels da imagem. As capturas novas ficam no diretório de saída para inspeção. Atualize as referências somente após revisão visual intencional. Nos outros renderizadores e escalas, execute os testes de geometria e interação com as variáveis de captura e referência ausentes.
