# PrataOS 1.0 — layout e decoração de fábrica

## Papel de parede e login

Resonance Xenon 2 é o papel de parede de fábrica. O original 5120 × 2880 de
`PrataOS Art/Wallapers/Xenon/Resonance Xenon 2.png` é versionado com seu SHA-256
e instalado em `/usr/share/wallpapers/PrataOS-Xenon-2.png`. O Plasma aplica
esse fundo na primeira execução do script de atualização, em áreas de
trabalho com o plugin de imagem e sem uma imagem configurada. A escolha
continua editável pelas configurações do Plasma.

O SDDM seleciona Breeze por configuração de distribuição. O arquivo
`theme.conf.user` aponta para a mesma imagem e usa os controles nativos
do greeter. Esses padrões entram no Stage 4 Core/Full e no Live gráfico.
Para voltar ao fundo Breeze no login, remover o override de fundo pelo
módulo Tela de Login do SDDM ou remover seu `theme.conf.user`.

## Layout e decoração

Requisitos: painel inferior flutuante, adaptativo, cantos arredondados pelo
Breeze nativo; Kickoff com logo PrataOS junto ao gerenciador de tarefas por
ícones; bandeja e relógio à direita. Usar dois espaçadores expansíveis e
preservar os widgets e favoritos existentes. A centralização visual pode
variar com a largura da bandeja; testar em resoluções diferentes. Não alterar
painéis com widgets personalizados, não criar daemon nem fork do Plasma.
O modo adaptativo e flutuante pode alterar a forma/opacidade quando uma janela
encosta no painel, conforme o comportamento nativo.

Preservar o cursor padrão nativo do Plasma, sem impor tema de cursor.
Decoração Nothing SVG 1.2 (Aurorae, autor Jomada) incorporada ao repositório
para instalação e seleção no próximo build. Nothing não deve
alterar o tema Plasma, ícones, cores ou cursor. Preferências editáveis pelo
usuário em `/etc/xdg` como defaults; nenhuma chave imutável. Manter Breeze como
alternativa. `BorderlessMaximizedWindows=false` no KWin e
`DrawBorderOnMaximizedWindows=true` no Breeze. Esta última chave não é global:
a decoração Nothing precisa ser testada para confirmar bordas maximizadas e
lado a lado. Não afirmar que a opção Breeze controla Aurorae.

## Assets — Nothing 1.2

A decoração Aurorae original fornecida pelo mantenedor em `Nothing (1).tar.gz`
foi incorporada em `config/kde/vendor/Nothing/`. A licença GPLv3 declarada
nos metadados acompanha o material em `nothing-license.txt`, e a atribuição,
origem, hash do arquivo recebido e ajustes de espaços estão em `SOURCES.md`.
O gate verifica os arquivos e os hashes de `SHA256SUMS.nothing`.
A integração seleciona Aurorae v2 quando presente (Plasma 6.7.6) e aceita o
motor antigo em rootfs compatíveis. Não exige cursor externo, não instala tema
Plasma global e não baixa nada durante login ou instalação do sistema.
Os assets editáveis, licença e avisos devem acompanhar a distribuição.
Renderização e bordas com Nothing permanecem pendentes de homologação.

## Cantos das janelas

Cantos superiores e inferiores suavemente arredondados em janelas normais são
requisito, ainda não homologado. Aurorae SVG sozinho não garante recorte dos
quatro cantos do conteúdo. Avaliar efeito KWin Rounded Corners com versão
compatível, raio discreto (proposta 8 px lógicos), excluir fullscreen/jogos e
verificar NVIDIA K2 e VMware K1 antes de integrar. Não introduzir plugin binário
externo automaticamente. A configuração de bordas em Nothing também permanece
pendente de teste.

## QA

`bash tests/media/check-plasma-desktop.sh` testa layout simulado, sintaxe e
gate de assets. No próximo build consolidado: primeiro login de usuário novo
em Core, Full e QA Live; testar posição do menu, aplicativos, bandeja, painel
adaptativo/flutuante, preservação do cursor padrão, troca claro/escuro, janelas Qt/GTK/XWayland,
maximização/tiling e jogos em fullscreen. Preservar Core 02.8 e ISOs anteriores.

`bash tests/media/check-plasma-branding.sh` verifica a instalação offline e a
aplicação simulada do papel de parede. Na mídia nova, verificar a imagem no
SDDM e na primeira sessão, a legibilidade dos controles do login, senha
incorreta e correta, e a persistência de uma troca de fundo após reiniciar.
