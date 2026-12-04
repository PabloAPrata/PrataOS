# QA em VMware — configuração da VM e instalação da ISO Core

Registro do passo a passo executado em 04/12/2026 para testar a ISO Core
(`gentoo-performance-core-amd64.iso`) no VMware Workstation. Serve como referência
para a futura tela de instalação (GUI) ou para adoção de um instalador consolidado.
Inclui a validação do primeiro boot do sistema instalado e a resolução do problema
de conectividade NAT no host Windows.

## 1. Preparação

- ISO conferida por SHA-256 contra `artifacts/iso/SHA256SUMS` (`e564611e...`).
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
| Local | `D:\Code\Projetos\Prata\artifacts\vms\gentoo-iso-virtual-qa` |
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
**Não é uma distro gráfica** — Plasma/KDE só aparece após a instalação.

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

## 7. Observações para a futura tela de instalação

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

## 10. Resultados e pendências

- Instalação **concluída** em 04/12/2026: payload verificado (SHA-256), plano mostrado, senhas aceitas (com avisos de senha fraca), ESP e Btrfs criados, Stage 4 extraído, systemd-boot instalado, entrada prata-k1.conf publicada na ESP. Sistema `f6c48c04-3cf1-4c8a-b4f6-a8f6c7a531d3`.
- Boot do sistema instalado **validado** com a ISO desconectada, usando K1 e
  a entrada `prata-k1.conf`.
- Desktop Plasma e login local **validados**.
- Detecção do adaptador E1000 adicionado após a instalação offline
  **validada**.
- Conectividade com a internet **restabelecida**, conforme confirmação do usuário.
- Registrar as saídas dos testes de DHCP, rota, DNS e HTTPS da seção 9.4.
- Validar a conexão automática após reiniciar a VM.
- Verificar a presença e as associações dos 10 aplicativos Core (Konsole, Dolphin, Kate, Ark, Spectacle, Gwenview, plasma-nm, plasma-pa, kscreen, kinfocenter). **Pendência de QA confirmada em 04/12/2026:** Konsole e Dolphin estão ausentes do Stage 4 da ISO Core (executáveis, registros de Portage e `.desktop` ausentes). Correção aplicada no código-fonte (grupo `desktop` agora declara os 10 aplicativos Core; `tests/media/check-stage4.py` verifica executáveis, registros e `.desktop` antes do empacotamento). Reconstrução do Stage 4 e da ISO Core pendente na próxima revisão; associações a validar após a reconstrução.
- Validar áudio, vídeo, aceleração gráfica virtual e consumo de recursos em repouso.
- Testar o gerenciamento de pacotes e atualizações pelo Portage.
- Validar a ISO Recovery.
- Perfil physical (NVIDIA/K2) não testado nesta rodada — só virtual.
- Consolidar os resultados da Fase 13; a validação virtual não substitui a
  homologação em hardware físico.
