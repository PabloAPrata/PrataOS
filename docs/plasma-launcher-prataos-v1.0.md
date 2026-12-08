# PrataOS 1.0 — ícone do menu Plasma

O Kickoff nativo permanece como lançador do painel. A identidade visual usa
os SVGs preto e branco fornecidos pelo projeto; ambos têm a mesma geometria.
O SVG simbólico reutiliza o path original e ajusta somente a área visível
quadrada e a cor (`ColorScheme-Text`, `currentColor`). Breeze claro/escuro
usa a cor de texto correspondente, não necessariamente #000000/#ffffff
exatos. O destaque do mouse, acessibilidade e funções do menu são nativos.

A configuração é aplicada pelo mecanismo de updates do Plasma (uma vez por
perfil), apenas ao Kickoff com ícone padrão, sem reescrever o painel ou
substituir um ícone personalizado. Não há daemon, fork, serviço adicional ou
alteração dos arquivos pertencentes ao KDE. A instalação do tema hicolor
ocorre nas cópias de build Core/Full e no Live gráfico QA. O Live textual
K0/Recovery não possui painel; o payload assinado não é alterado em QA.

## Validação

`bash tests/media/check-plasma-branding.sh`: sintaxe, SVG, integração na
cópia de rootfs e verificação simulada do script JS (quando Node disponível).
O gate Stage4 exige os dois arquivos de integração. No próximo build, testar
primeiro login em Live gráfico e Core/Full instaladas; alternar Breeze claro e
escuro sem logout, verificar contraste, escala 100/200%, hover e abrir menu.
Validar também preservação de ícone escolhido manualmente. A renderização
real pelo Plasma, ordem de execução no primeiro login e troca de tema ainda
não foram homologadas. A Core 02.8 e as ISOs existentes ficam intactas.
