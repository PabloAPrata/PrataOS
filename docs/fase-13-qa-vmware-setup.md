# QA em VMware — configuração da VM e instalação da ISO Core

Registro do passo a passo executado em 04/12/2026 para testar a ISO Core
(`gentoo-performance-core-amd64.iso`) no VMware Workstation. Serve como referência
para a futura tela de instalação (GUI) ou para adoção de um instalador consolidado.
Inclui a validação do primeiro boot do sistema instalado e a resolução do problema
de conectividade NAT no host Windows.

**Última atualização: 07/12/2026.** Preservam-se as rodadas históricas CLI e QA de 04–06/12. A Core candidata foi instalada por meio da ISO integrada E6 em VM isolada; C03 permanece parcial. Ver [relatório 02.8](homologacao-core-02.8.md) e ROADMAP para os checkpoints atuais.

## 1. Preparação

- Registro histórico: ISO conferida por SHA-256 contra `artifacts/iso/SHA256SUMS` (`e564611e...` na rodada documentada). Esse prefixo pertence ao manifesto anterior e não identifica a Core publicada original preservada atualmente (`c1c970a0...`) nem a candidata A04 (`1c3aadb4...`). Para novos testes, conferir o hash integral da revisão escolhida com seu próprio manifesto.
- VM de QA anterior (`gentoo-iso-physical-qa`) removida pelo usuário.
- Pré-requisitos do ambiente VMware para a rodada completa de QA:
  - `disk.EnableUUID = "TRUE"` no arquivo `.vmx` antes do boot da ISO
    (ver seção 3).
  - `VMware DHCP Service` (`VMnetDHCP`) habilitado e em execução no Windows
    para os testes de rede NAT.
  - `VMware NAT Service` habilitado e em execução no Windows para os testes
    de rede NAT.
  - VMnet8 configurada como NAT, com DHCP habilitado no Virtual Network Editor.

A instalação da ISO Core continua sendo offline. Os requisitos de NAT e DHCP
aplicam-se à validação de conectividade após a instalação, não à execução
do instalador.

## 2. Criação da VM (Workstation, assistente Custom)

| Campo | Valor |
| --- | --- |
| Nome | `gentoo-iso-virtual-qa` |
| Local (histórico) | `D:\Code\Projetos\Prata\artifacts\vms\gentoo-iso-virtual-qa`; checkout atual: `D:\Code\Projetos\PrataOS` (confirmar o caminho `.vmx` antes de operar) |
| Compatibilidade de hardware | Workstation 25H2 or later |
| Guest OS | Linux → Other Linux 6.x kernel 64-bit |
| Firmware | UEFI (Options → Advanced → Firmware type); Secure Boot desmarcado |
| Processadores | 1 socket × 8 núcleos = 8 vCPUs |
| Memória | 12416 MB (12 GiB) |
| Disco | SCSI (lsilogic), 40 GiB, vazio, split em múltiplos arquivos |
| CD-ROM | ISO Core conectada (SATA) |
| Rede | Sem adaptador durante a instalação (`Do not use a network connection`); NAT adicionado após a instalação |
| I/O controller | LSI Logic (recomendado) |

## 3. Problema: disco SCSI não expõe by-id

O instalador exige o disco identificado por `/dev/disk/by-id/IDENTIFICADOR`
(`installer/storage-layout.sh` valida regex `^/dev/disk/by-id/[^/]+$` e exige symlink).

Sem configuração, a VM mostra:

- `lsblk` → SERIAL e WWN vazios
- `/dev/disk/by-id/` → só lista o CD-ROM (`sr0`)

**Solução:** com a VM completamente desligada (não suspensa), fazer backup do
arquivo `.vmx` e adicionar ou atualizar a propriedade abaixo, sem duplicá-la
(equivalente ao que a VM `gentoo-iso-qa` do projeto já usa).

```ini
disk.EnableUUID = "TRUE"
```

Recarregar a configuração da VM no Workstation. Após inicializar a ISO e rodar
`udevadm settle`:

- `lsblk` → SERIAL `6000c2941187bb54b4c0f877b57617b1`, WWN `0x6000c2941187bb54b4c0f877b57617b1`
- `/dev/disk/by-id/` → `scsi-36000c2941187bb54b4c0f877b57617b1 -> ../../sda`
  e `wwn-0x6000c2941187bb54b4c0f877b57617b1 -> ../../sda`

## 4. Boot da ISO

A ISO inicia em UEFI a partir do SquashFS (Dracut → K0 Live). Console de texto
(`Gentoo Prata K0 Live`), login automático como `root` em `prata-live`.
**Nesta mídia histórica, o Live não é gráfico** — Plasma/KDE só aparece após a instalação. A mídia gráfica de QA independente, construída em 06/12, é tratada na seção 13; não confundir as duas.

## 5. Execução do instalador

```bash
prata-install /dev/disk/by-id/scsi-36000c2941187bb54b4c0f877b57617b1 virtual prata usuario
```

O instalador:

1. Verifica o manifesto SHA-256 dos arquivos (`stage4`, `k0.tar.zst`, `k1.tar.zst`,
   `nvidia-k2-595.112.07.tar`) — **falha antes de qualquer gravação** se houver divergência;
2. Confirma que o disco é vazio (sem partições, sem assinaturas, sem mounts, sem swap);
3. Mostra o plano: GPT com ESP FAT32 de 2 GiB (`PRATA-ESP`) + Btrfs no restante
   (`PRATA-BTRFS`), com subvolumes `@root @home @games @ai @render @cache @snapshots @swap`;
4. Pede a senha da conta local e a senha de root (**distintas**);
5. Exige a confirmação exata do disco antes de gravar:
   `FORMATAR <IDENTIFICADOR> <BYTES>`.

### Erro observado: senhas iguais

A primeira tentativa foi rejeitada com:

```
Use senhas distintas para a conta local e root.
```

Causa: as duas senhas eram iguais. Reexecutar com senhas distintas resolveu.

## 6. Estados do instalador (fluxo esperado)

| Etapa | Saída |
| --- | --- |
| Verificação de payload | `gentoo-prata-core-stage4.tar.zst: OK`, `k0.tar.zst: OK`, `k1.tar.zst: OK`, `nvidia-k2-595.112.07.tar: OK` |
| Plano | `Disco vazio: ... (/dev/sda), 42949672960 bytes` + plano GPT/Btrfs |
| Senhas | `Senha de usuario:` / `Repita a senha de usuario:` / `Senha de root:` / `Repita a senha de root:` |
| Confirmação | `Digite exatamente para confirmar: FORMATAR <id> <bytes>` |
| Gravação | `sgdisk` → `mkfs.fat` (ESP) → `mkfs.btrfs` → subvolumes → `chattr +C @swap` |
| Extração | Stage 4 extraído em `/` com `zstd` + `tar`, fstab gerado, systemd-boot instalado na ESP |

## 7. Observações históricas para a futura tela de instalação

As observações abaixo registram o planejamento inicial do fluxo CLI. A arquitetura vigente é a do [Prata Installer v0.2](prata-installer-v0.2.md): UI Qt/Kirigami, Engine Rust, D-Bus, Polkit e executor compartilhado. Não criar uma segunda implementação da lógica de armazenamento nem executar scripts privilegiados diretamente pela UI. Aplicam-se os contratos normativos atuais, inclusive a confiança assinada antes de gravação.

- O instalador é **console-first** e não tem GUI. Uma tela gráfica seria uma camada
  nova (ex.: GTK/Qt) que chama `prata-install` ou replica o fluxo de `storage-layout.sh`.
- O fluxo é **linear e determinístico**: verificação → plano → senhas → confirmação →
  gravação → extração → boot. Uma UI pode mapear cada etapa a um passo de wizard.
- A verificação de payload (SHA-256) deve ser **antes** de qualquer gravação —
  é o ponto de segurança mais importante.
- A confirmação exata do token `FORMATAR ...` é o ponto de não retorno — a UI deve
  exigir interação explícita do usuário (checkbox + digitação) antes de qualquer escrita.
- O instalador é **offline** (não instala nada pela rede) — a UI deve preservar essa
  propriedade ou documentar a exceção.
- O `.vmx` precisa de `disk.EnableUUID = "TRUE"` antes do boot — a UI de QA deve
  validar isso ou a instalação falhará na identificação do disco.
- Para testes com rede NAT, o ambiente de QA deve verificar se os serviços
  VMware NAT e DHCP estão em execução no host Windows (ver seção 9).
  A ausência desses serviços não deve bloquear a instalação offline.

## 8. Primeiro boot do sistema instalado

Em 04/12/2026, a VM foi reiniciada com a ISO Core desconectada. O sistema
instalado inicializou pelo kernel `6.18.65-gentoo-prata-k1`, usando a entrada
`prata-k1.conf` do systemd-boot.

- KDE Plasma 6.7.6 / Wayland: desktop e painel carregados.
- Login com a conta local: bem-sucedido.
- Adaptador de rede NAT: adicionado após a instalação offline, com
  `Connect at power on` marcado.
- Emulador de terminal e gerenciador de arquivos: não apareciam como
  aplicativos padrão no KDE; a presença efetiva de Konsole e Dolphin ainda
  precisa ser verificada.

## 9. Problema: rede NAT indisponível após a instalação

### 9.1. Sintomas e diagnóstico no guest

O applet de rede do Plasma apresentava estado desconhecido e a interface
Ethernet aparecia como indisponível no NetworkManager.

O diagnóstico foi executado em um TTY do sistema instalado, usando o kernel K1,
sem recorrer ao K0 Live ou a chroot. O TTY pode ser acessado com `Ctrl+Alt+F3`.
Se o Workstation interceptar o atalho, pressionar `Ctrl+Alt+Espaço`, soltar
apenas Espaço e pressionar `F3`, mantendo `Ctrl+Alt`.

Comandos de diagnóstico no Gentoo (como root):

```bash
uname -r
systemctl status NetworkManager --no-pager
lsmod | grep -E 'e1000|vmxnet|virtio_net'
nmcli general status
nmcli device status
nmcli connection show
ip link show ens36
cat /sys/class/net/ens36/carrier
nmcli -f GENERAL.STATE,GENERAL.REASON,WIRED-PROPERTIES device show ens36
ethtool ens36
ip route
journalctl -b -u NetworkManager --no-pager
dmesg | grep -Ei 'e1000|vmxnet|ethernet|virtio_net'
```

`ens36` é o nome observado nesta VM; em outras VMs, identificar a interface
correta com `ip -br link` ou `nmcli device status`.

| Verificação | Resultado observado |
| --- | --- |
| Driver E1000 | Módulo `e1000` carregado; dispositivo PCI reconhecido |
| Interface Ethernet | `ens36` (renomeada de `eth0`) |
| NetworkManager | Em execução, serviço D-Bus adquirido |
| Cliente DHCP | Cliente interno do NetworkManager inicializado |
| Perfil Ethernet | Conexão cabeada existente |
| Estado administrativo | `UP` |
| Estado do link | `NO-CARRIER`, `state DOWN` |
| `/sys/class/net/ens36/carrier` | `0` |
| NetworkManager | `20 (não disponível)`; carrier desligado |
| `ethtool ens36` | `Link detected: no` |
| Rota | Sem rota padrão |
| DNS | `/etc/resolv.conf` aponta para `/run/systemd/resolve/stub-resolv.conf`, com `nameserver 127.0.0.53` |

O kernel K1 detectou o hardware adicionado após a instalação, e o
NetworkManager reconheceu a interface. A falha observada era anterior à
obtenção de endereço IP via DHCP: ausência de link Ethernet. Não havia
evidência que justificasse recompilar o kernel, alterar o DNS ou reconstruir
o Stage 4.

### 9.2. Diagnóstico no host Windows

No Virtual Network Editor (`Edit → Virtual Network Editor`), a VMnet8
estava configurada como NAT, com DHCP habilitado e conexão ao host ativa.
A sub-rede desta rodada era `192.168.190.0/24` (não é um valor fixo exigido
pelo projeto).

No PowerShell:

```powershell
Get-NetAdapter -IncludeHidden |
    Where-Object { $_.InterfaceDescription -match "VMware" } |
    Format-Table Name, Status, InterfaceDescription

Get-Service -DisplayName "*VMware*" |
    Format-Table Status, Name, DisplayName
```

| Componente | Estado observado antes da correção |
| --- | --- |
| VMware Network Adapter VMnet8 | `Up` |
| VMware Network Adapter VMnet1 | `Up` |
| VMware Authorization Service | `Running` |
| VMware DHCP Service (`VMnetDHCP`) | `Stopped` |
| VMware NAT Service | `Stopped` |

O estado `Up` dos adaptadores do Windows e o DHCP habilitado no editor
não garantem que os serviços NAT e DHCP estejam em execução.

### 9.3. Procedimento de correção

Executar o PowerShell **como administrador**:

```powershell
Set-Service -Name "VMnetDHCP" -StartupType Automatic
Set-Service -Name "VMware NAT Service" -StartupType Automatic

Start-Service -Name "VMnetDHCP"
Start-Service -Name "VMware NAT Service"

Get-Service -Name "VMnetDHCP", "VMware NAT Service" |
    Format-Table Status, Name, StartType
```

Estado esperado: ambos os serviços `Running`, com inicialização `Automatic`.

Com a VM ligada, em `VM → Settings → Hardware → Network Adapter`, confirmar:

- `Connected`;
- `Connect at power on`;
- `NAT`.

Se necessário, desconectar e reconectar o adaptador virtual. Conferir novamente
o carrier no Gentoo. Não usar `Restore Defaults` no Virtual Network Editor
como primeira medida, pois isso pode afetar outras VMs.

Se o carrier permanecer em `0`, investigar separadamente o link virtual e
a configuração `ethernet*.present`, `ethernet*.connectionType` e
`ethernet*.startConnected` do `.vmx`. Serviços NAT/DHCP parados não demonstram,
isoladamente, a causa da ausência de carrier.

### 9.4. Validação da conectividade

Após o restabelecimento do link, verificar no Gentoo:

```bash
cat /sys/class/net/ens36/carrier
nmcli device status
ip -br addr
ip route
```

Esperado: carrier `1`, interface conectada, endereço IPv4 obtido via DHCP
na sub-rede NAT configurada e rota padrão. Caso a interface ainda esteja
desconectada, tentar ativar o perfil Ethernet existente:

```bash
nmcli device connect ens36
```

Testes de aceitação:

```bash
ping -c 3 1.1.1.1
getent hosts gentoo.org
curl -I --max-time 15 https://www.gentoo.org
```

A ausência de resposta ICMP, isoladamente, não invalida uma conexão HTTPS
funcional. Reiniciar a VM e confirmar que a conexão é restabelecida
automaticamente.

**Resultado da rodada (04/12/2026):** acesso à internet restabelecido,
confirmado pelo usuário após a orientação de correção dos serviços VMware.
A falha identificada estava na infraestrutura do host Windows. Não foi
necessário alterar o instalador, recompilar o kernel ou reconstruir a ISO.
As saídas dos testes finais e a persistência da conexão após reboot ainda
não foram registradas; a causa exata do `NO-CARRIER` inicial não foi
isolada separadamente.

## 10. Resultados e pendências da rodada histórica (04/12/2026)

- Instalação **concluída** em 04/12/2026: payload verificado (SHA-256), plano mostrado, senhas aceitas (com avisos de senha fraca), ESP e Btrfs criados, Stage 4 extraído, systemd-boot instalado, entrada prata-k1.conf publicada na ESP. Sistema `f6c48c04-3cf1-4c8a-b4f6-a8f6c7a531d3`.
- Boot do sistema instalado **validado** com a ISO desconectada, usando K1 e
  a entrada `prata-k1.conf`.
- Desktop Plasma e login local **validados**.
- Detecção do adaptador E1000 adicionado após a instalação offline
  **validada**.
- Conectividade com a internet **restabelecida**, conforme confirmação do usuário.
- Registrar as saídas dos testes de DHCP, rota, DNS e HTTPS da seção 9.4.
- Validar a conexão automática após reiniciar a VM.
- **Pendência histórica de QA (04/12/2026):** Konsole e Dolphin ausentes do Stage 4 testado (executáveis, registros Portage e `.desktop`). A lista intermediária previa 10 aplicativos, incluindo Kate. Atualização A03–A05: a lista canônica agora tem 9 aplicativos — Konsole, Dolphin, Ark, Spectacle, Gwenview, plasma-nm, plasma-pa, kscreen e kinfocenter — sem Kate. `tests/media/check-stage4.py` aprovou sua presença no Stage 4 reconstruído de 828 registros; associações e presença no sistema efetivamente instalado continuam pendentes em C03. Ver [documentação Core](fase-13-stage4-iso-core.md).
- Validar áudio, vídeo, aceleração gráfica virtual e consumo de recursos em repouso.
- Testar o gerenciamento de pacotes e atualizações pelo Portage.
- Validar a ISO Recovery (pendência desta rodada; boot e recuperação históricos estão registrados no contrato de armazenamento; regressão da mídia publicada original permanece em 03.6).
- Perfil physical (NVIDIA/K2) não testado nesta rodada — só virtual.
- Consolidar os resultados da Fase 13; a validação virtual não substitui a
  homologação em hardware físico.

## 11. Infraestrutura atual de QA (05–06/12/2026)

### 11.1. Ambientes e responsabilidades

| Ambiente | VM / localização | Acesso e finalidade |
| --- | --- | --- |
| Host de operação | Windows + WSL2; checkout `/mnt/d/Code/Projetos/PrataOS` | Operador, scripts de controle e transferência de artefatos. |
| Builder | `artifacts/vms/gentoo-builder/gentoo-builder.vmx` | `192.168.190.129`, `gentoo-builder`, K0 `6.18.65-gentoo-dist-bin`; SSH root autorizado para builds e verificações. |
| Testing instalada | `artifacts/vms/gentoo-testing/gentoo-testing.vmx` | `192.168.190.130`, `gentoo-performance`, K1 `6.18.65-gentoo-prata-k1`; conta `prataqa`, SSH/SCP e diagnósticos. |
| QA Live independente | VM descartável a preparar/verificar para 02.4-J | Boot pela ISO QA com K0 e sessão `plasmaqa`; sem reutilizar a Testing instalada como prova de boot Live. |

Os endereços foram observados na VMnet8 NAT `192.168.190.0/24`; podem mudar. Confirmar o hostname, a identidade SSH e o kernel antes de operar. Não usar o acesso root da Builder para a Testing ou para outro host. A conta `prataqa` da Testing não é a conta `plasmaqa` prevista para o Live. Não distribuir chaves privadas nem incluir credenciais nas mídias, logs ou no Git.

### 11.2. SSH a partir do WSL2

A chave `~/.ssh/prata-testing` foi validada na Testing em 05/12. Em 06/12, a chave dedicada `~/.ssh/prata-builder` foi autorizada na Builder, preservando a chave anterior. O acesso root retornou `root` e `gentoo-builder`; após reinicialização normal, uma nova consulta remota foi bem-sucedida. A recuperação do acesso ocorreu por console local autorizado; não é procedimento rotineiro de QA. Não deixar o shell temporário de depuração ativo.

Comandos de verificação não destrutivos, no WSL2:

```bash
ssh -o BatchMode=yes -o IdentitiesOnly=yes -i ~/.ssh/prata-testing \
    prataqa@192.168.190.130 'whoami; hostname; uname -r'

ssh -o BatchMode=yes -o IdentitiesOnly=yes -i ~/.ssh/prata-builder \
    root@192.168.190.129 'whoami; hostname; uname -r'
```

Esperados, respectivamente: `prataqa`, `gentoo-performance`, `6.18.65-gentoo-prata-k1`; e `root`, `gentoo-builder`, `6.18.65-gentoo-dist-bin`. Se a identidade do host mudar, confirmar o fingerprint diretamente no console autorizado antes de atualizar `known_hosts`. Não desativar a verificação da chave de host nem aceitar uma identidade divergente automaticamente.

### 11.3. SCP e transferência de artefatos

QA05 validou a transferência de um arquivo temporário por SCP para a Testing, leitura do conteúdo e remoção. Exemplo de repetição, somente quando autorizado, no WSL2:

```bash
(
    set -euo pipefail
    opts=(-o BatchMode=yes -o IdentitiesOnly=yes -i ~/.ssh/prata-testing)
    host=prataqa@192.168.190.130
    local_tmp=$(mktemp)
    remote_tmp=''
    trap 'rm -f -- "$local_tmp"; if [[ -n "$remote_tmp" ]]; then ssh "${opts[@]}" "$host" "rm -f -- $remote_tmp" || true; fi' EXIT
    printf 'prata-qa-transfer\n' > "$local_tmp"
    remote_tmp=$(ssh "${opts[@]}" "$host" 'mktemp /tmp/prata-scp.XXXXXXXX')
    [[ "$remote_tmp" =~ ^/tmp/prata-scp\.[[:alnum:]]{8}$ ]] || { remote_tmp=''; exit 1; }
    scp "${opts[@]}" "$local_tmp" "$host:$remote_tmp"
    ssh "${opts[@]}" "$host" "cat -- $remote_tmp"
    local_sha=$(sha256sum "$local_tmp" | cut -d ' ' -f1)
    remote_sha=$(ssh "${opts[@]}" "$host" "sha256sum -- $remote_tmp" | cut -d ' ' -f1)
    [[ "$local_sha" == "$remote_sha" ]]
)
```

O exemplo é um procedimento de regressão sugerido, não uma nova execução registrada. Para arquivos de build e ISOs, usar diretório separado, validar SHA-256 na origem e no destino e preservar o log. Uma cópia parcial não é artefato aprovado. Não sobrescrever `artifacts/iso/` nem os releases de produção na Builder.

### 11.4. Open VMware Tools na Testing

Instalado `app-emulation/open-vm-tools` 13.0.10 com `USE="-X -resolutionkms -multimon"`; configuração persistente registrada em `/etc/portage/package.use/99-prata-vmware-qa`. Os serviços `vmtoolsd.service` e `vgauthd.service` foram verificados ativos e habilitados. Isso comprova a infraestrutura instalada no convidado K1, não redimensionamento gráfico, clipboard, aceleração ou funcionamento em K2/K3.

Consulta pela conta `prataqa`:

```bash
systemctl is-active vmtoolsd.service vgauthd.service
systemctl is-enabled vmtoolsd.service vgauthd.service
```

A adoção na Full permanece restrita ao perfil virtual K1/VMware conforme C02.1; a instalação e habilitação condicionais da release ainda precisam ser verificadas. Não instalar VMware Tools no perfil físico nem alterar a Core/Recovery publicadas por causa da QA.

### 11.5. Privilégios restritos na Testing

O registro QA05 de 05/12 descrevia a conta `prataqa` sem sudo instalado. Posteriormente, por autorização do operador, o sudo foi instalado com permissão **PASSWD apenas para duas consultas exatas** do Polkit:

```bash
sudo -n /usr/bin/journalctl --no-pager -u polkit.service
sudo -n /usr/bin/systemctl --no-pager status polkit.service
```

A autorização exige senha; `-n` impede prompt interativo e falha se não houver credencial válida no contexto. O operador pode autenticar com `sudo -v` na sessão apropriada. O cache não é garantido entre sessões SSH ou terminais; não repetir chamadas que falharam por autenticação. Não usar `NOPASSWD`, shell root, `sudo` genérico, alterações de serviços ou comandos adicionais sem autorização. Foram verificados `sudo -l`, a leitura do journal após autenticação e a recusa de `sudo -n /usr/bin/id`. O status do serviço é uma consulta autorizada, não um direito de iniciar ou parar o Polkit.

A política não concede privilégios administrativos gerais a `prataqa`. O Polkit da mídia Live tem política e credencial próprias, independentes da Testing. Não reutilizar a senha da Builder ou da Testing no Live.

### 11.6. Controle do VMware e uso de agentes

QA05 validou foco da janela VMware pelo host, enumeração estrutural de janelas, operações de mouse/menu e envio não destrutivo de teclado ao console. A captura multimodal retornou uma imagem interpretável da janela do VMware; o console do guest estava preto naquela captura. Não há evidência visual suficiente de que a tecla chegou a uma sessão gráfica do convidado, nem de aprovação de diálogo Polkit por automação. Não tratar essas capacidades como homologação de UI.

SSH/SCP são preferenciais para verificações de terminal. Windows-MCP é opcional para controle da interface do host, mediante autorização e observação do operador. Se houver conflito com entrada humana, interromper e restabelecer o controle de forma explícita. Agentes auxiliares, quando utilizados, devem seguir `AGENTS.md`, receber tarefas simples e delimitadas e não repetir operações indefinidamente. A interação administrativa real continua responsabilidade do operador. Nunca executar comandos destrutivos, conectar discos físicos, desligar VMs ou modificar políticas sem autorização.

### 11.7. Evidência da Builder em 06/12

A consulta remota registrou 231 GiB livres (`df -h`), 21 GiB RAM (20 GiB disponíveis) e ausência de swap. As oito ferramentas `catalyst`, `grub-mkrescue`, `xorriso`, `mksquashfs`, `dracut`, `zstd`, `dmsetup` e `gpgv` estavam presentes. Os seis hashes dos insumos QA conferiram e o Engine existente passou no teste `tests/engine/check-inventory-dbus.sh` no WSL2 (`live=False`, esperado). São verificações de infraestrutura e contrato, não homologação de runtime no Live.

## 12. Regressões das mídias Core e Recovery

| Checkpoint | Mídia | Situação |
| --- | --- | --- |
| 03.5 | Core publicada original, 833 registros | Revalidar hash original, boot UEFI, instalação offline e boot; pendente. |
| C03 | Nova Core candidata, 828 registros, sem Kate | Integridade e presença estática dos 9 apps aprovadas; repetir boot, adulteração, instalação, login, apps/BL-001, DHCP/DNS/HTTPS após reboot e áudio; pendente. |
| 03.6 | Recovery publicada original | Regressão de restauração `@root` e ESP, preservando `@home`; pendente. |
| 03.3–03.4 | Full definitiva com Installer v0.3 | Integração e homologação em VM pendentes; não substituir pelos ensaios da ISO QA. |

Ver [documentação Core](fase-13-stage4-iso-core.md) e [contrato de armazenamento](contrato-armazenamento-recuperacao.md). A candidata A04 inclui uma Recovery própria, que não substitui a publicada automaticamente. Manter VMDKs de QA separados, sem acesso a dispositivos físicos, e autorizar individualmente operações destrutivas.

## 13. Live gráfico independente — tarefa 02.4

**Histórico 02.4-I: validada quanto à construção em 06/12/2026.** O script `build/build-qa-live.sh` com `config/qa-live/` gerou a ISO separada com K0, baseada no Stage 4 Core original de 833 registros. O log confirmou seis hashes de insumos, quatro arquivos do payload, assinatura QA válida, kernel/initramfs, SquashFS e entrada El Torito UEFI. Não houve comprovação de boot ou diálogo Polkit nesta execução.

| Item | Registro |
| --- | --- |
| Artefato | `gentoo-performance-qa-live-amd64.iso` |
| SHA-256 informado pelo build | `f1f65dee7a1280024dbf3b28b7f0dce5e126f7aa4b48874a0ccb976c1ced610e` |
| Caminho esperado na Builder | `/var/lib/gentoo-performance/qa-live/releases/gentoo-performance-qa-live-amd64.iso` |
| Log da execução | `/var/lib/gentoo-performance/qa-source.ajDsHMJf/build-qa-live.log` |
| Fingerprint QA | `89C3621771AA3149D66DCD5EA8A849EFFCFEF511` (`Prata Core QA only`) |

Confirmar existência, tamanho e SHA-256 do arquivo publicado na Builder e da cópia para o host antes de inicializar uma VM independente. O log registra geração no diretório temporário e hash final; a conferência no caminho de publicação ainda é necessária. Preservar a cópia de QA em diretório separado das mídias de produção.

### 13.1. Procedimento de homologação (02.4-J; checklist histórico)

- [ ] Boot UEFI da ISO identificada pelo hash, K0, mídia montada somente leitura e protegida pelo inventário real.
- [ ] SDDM, Plasma/KWin Wayland, sessão `plasmaqa` local e ativa em `seat0`, sem privilégios administrativos; agente KDE Polkit registrado.
- [ ] Serviço `prata-qa-engine.service`, barramento D-Bus de sistema, dependências do preflight, `GetInventory` e `Prepare` conformes ao contrato.
- [ ] Referência assinada de QA correspondente ao payload original; proteção dos arquivos e ferramentas necessárias, incluindo `scsi_debug` e Python D-Bus.
- [ ] Dispositivo de teste descartável, sem partições/assinaturas, identificado por ID persistente, tamanho e `diskseq`; sem discos físicos ou VMDKs de produção expostos.

O Live deve operar sem rede de produção. A credencial administrativa temporária, se necessária, será criada interativamente pelo operador apenas no convidado Live, sem registrá-la. O console privilegiado temporário é exclusivo da mídia descartável. Não flexibilizar a política Polkit nem inserir credenciais em uma release.

### 13.2. Ensaios de interação (02.4-K–N)

Executar a simulação pelo cliente na sessão gráfica ativa, com plano novo em cada cenário, nunca a ação de gravação ou o executor real:

| ID | Interação | Resultado exigido |
| --- | --- | --- |
| 02.4-K | Aprovar efetivamente o diálogo Polkit | `simulated`, conforme contrato, zero escritas. |
| 02.4-L | Recusar efetivamente a autorização | Recusa de autorização conforme contrato, zero escritas. |
| 02.4-M | Cancelar o próprio diálogo | `cancelled`, conforme contrato, zero escritas. |
| 02.4-N | Consolidar evidências | Três resultados distintos, plano consumido conforme contrato, contadores preservados e logs. |

Registrar identidade do dispositivo, operações e setores escritos antes/depois (campos 5 e 7 de `/sys/class/block/<dispositivo>/stat`), descartes quando disponíveis, inspeção de partições/assinaturas e logs do cliente, Engine e Polkit. Não confundir encerramento do Engine, perda de serviço ou timeout com recusa/cancelamento real. Ver os critérios completos e o harness no [Installer v0.2](prata-installer-v0.2.md). A confiança oficial 02.3 continua bloqueada; o pacote assinado de QA não autoriza instalação real nem release.

**Limite desta atualização:** os resultados acima foram consolidados a partir dos registros de QA, ROADMAP e saídas de terminal do operador. Não houve acesso novo às VMs, execução dos exemplos, inspeção do checkout ou novos testes de boot/Polkit durante a atualização documental.

### 13.3. Resultado QA v2 e incidente VMware (06/12/2026)

ISO QA v2 construída, transferida e homologada nos três cenários reais, sem substituição manual de binários; contadores de escrita e descarte zerados nos dois discos no ensaio completo. Core/Full futuras ainda não reconstruídas com a correção. A mídia v2 está em `artifacts/iso/qa-live-polkit-v2/`, SHA-256 `6a2a5254a7e01d5ca0156abd5c2bb770c7e1b4c8219a17d01e255ad7209d2ae3`. VM Prata QA Live: UEFI, 8 vCPU, 12 GiB aproximadamente, rede desconectada; `/dev/sda` VMDK de 32 GiB, `/dev/sdb` `scsi_debug` de 9 GiB, `/dev/sr0` ISO no ensaio final. `plasmaqa` executou os três cenários em sessão Wayland local ativa. O primeiro boot da v2 foi interrompido por travamento do VMware antes da coleta final; a VM voltou após encerrar o processo VMX residual e reiniciar VMAuthdService no Windows com as demais VMs paradas/suspensas. Causa original não determinada. Após novo boot, os três resultados e os contadores antes/depois foram capturados. Não houve coleta do journal final; a regressão anterior com overlay possui logs. Ver `docs/qa-polkit-02.4.md` para evidências, hashes e limites.

Registro histórico de 06/12, anterior ao encerramento formal: 02.4-N.1–N.5 validadas; N.6 preparada para aplicação e revisão pelo operador; N.7 (encerramento formal) pendente. 02.5 é o próximo checkpoint funcional após N.7, com launcher de teste e sem escrita real; 02.3 permanece bloqueada.

## Atualização — Core integrada E6 (07/12/2026)

VM `PrataOS-Core-028`, UEFI, 4 vCPUs, 8 GiB, VMDK SCSI dedicado 80 GiB, sem rede. `disk.EnableUUID = "TRUE"` permitiu ID persistente. Instalação autorizada no VMDK novo, `--system-install` temporário, sete fases e boot K1 sem ISO. Preservar VM e discos históricos; novos ensaios 02.9/02.10 em discos descartáveis separados. As instruções históricas de QA acima não autorizam novas escritas. Ver relatório 02.8 para hashes e limites.
