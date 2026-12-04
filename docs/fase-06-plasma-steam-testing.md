# Tarefa 4 — Plasma e Steam na Testing

Validação em 04/12/2026 na VM Testing, com o K1
`6.18.65-gentoo-prata-k1`, Plasma 6.7.6 e os aplicativos já instalados.

## SDDM, sessão e aplicativos

- O SDDM iniciou no K1 com o compositor Wayland padrão do Gentoo e
  `kwin_wayland --drm`. O greeter abriu e o reboot confirmou o serviço
  no alvo gráfico.
- A conta local de teste `plasmaqa` foi criada a partir de `/etc/skel`,
  que continha apenas os arquivos de inicialização do Bash. Usei
  autologin temporário do SDDM para o primeiro acesso e removi sua
  configuração depois de confirmar a sessão Wayland ativa em `seat0`.
- O Plasma criou o painel inferior com o menu Kickoff, o gerenciador
  de tarefas, a bandeja e o relógio. O KRunner abriu pelo acionamento
  da ação de atalho padrão via D-Bus. O KWin usou Mesa llvmpipe no
  adaptador virtual.
- Abri Configurações do Sistema e Centro de Informações. A janela do
  Centro de Informações foi confirmada como cliente do XWayland.
  Firefox 161.0.1 abriu a tela de boas-vindas de um perfil novo.
  CraftLauncher abriu seu catálogo, incluindo a entrada do ArtCraft.

## PipeWire

A VM recebeu um controlador HDA virtual e teve os sockets
`pipewire.socket` e `pipewire-pulse.socket` habilitados para usuários, com
`wireplumber.service`. O teste reproduziu um tom de 440 Hz e confirmou o tom
no monitor da saída ALSA do controlador HDA pelo servidor PipeWire 1.6.9.
[Configuração de áudio VMware](https://knowledge.broadcom.com/external/article/376252/adding-sound-controller-on-virtual-machi.html)

`tests/desktop/check-pipewire.sh` repete a verificação a partir da sessão
gráfica do usuário de teste.

## Steam Flatpak

O primeiro lançamento revelou duas dependências. O Steam verifica
leitura e escrita em `/dev/uinput`. O pacote de regras do Gentoo e o
carregamento de `uinput` no boot permitem ao logind conceder acesso só
à sessão local ativa. A exceção `~amd64` se limita à revisão do pacote
`game-device-udev-rules` disponível no snapshot.

O Steam também usa XWayland. O Flatpak 1.18.4 havia sido compilado sem
`X`, deixando o caminho de `XAUTHORITY` indisponível no sandbox. A
correção recompila a mesma versão com `X`, incluindo o tratamento do
arquivo de autenticação. As flags do Portage e o carregamento de
`uinput` estão versionados em `config/`.

O ambiente usa Freedesktop Platform 26.08, com a extensão de
compatibilidade i386 e bibliotecas gráficas de 32 e 64 bits. A decisão
é usar primeiro as versões de Proton gerenciadas pelo próprio Steam.
[Empacotamento Steam no Flathub](https://github.com/flathub/com.valvesoftware.Steam)

Após a correção, confirmei `/run/flatpak/Xauthority`, o socket de
XWayland e o acesso a `/dev/uinput` dentro do sandbox. O Steam completou
a atualização do cliente, abriu **Sign in to Steam** e iniciou o
Steam WebHelper. A validação terminou nessa tela, antes da autenticação
em uma conta Steam. A execução de Proton e jogos fica para a etapa de gaming.

No reboot final, o K1 voltou ao greeter do SDDM, com `uinput`
carregado e as três unidades de usuário do áudio habilitadas. A
Testing ficou na tela de login, com o autologin de teste removido.

## Reaplicação

Para reproduzir as correções, aplique os arquivos de Portage desta tarefa
no rootfs de desktop e o arquivo de carregamento
`config/systemd/modules-load.d/steam-input.conf` em `/etc/modules-load.d/`.
Instale a mesma versão de Flatpak com a nova flag e as regras de entrada do
Gentoo. Habilite os serviços no sistema instalado.

```sh
emerge --newuse =sys-apps/flatpak-1.18.4 =games-util/game-device-udev-rules-20260625
systemctl enable sddm.service
systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service
```
