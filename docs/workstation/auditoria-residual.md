# Auditar os insumos e preparar a fila residual

Para o SSD dedicado, as mídias históricas e o plano de rotação, consulte a [retomada no Fanxiang](retomada-fanxiang.md).

Use a [recuperação a partir do Windows](recuperar-ambiente.md) e a extração seletiva autenticada. A seleção cobre os GPKGs, distfiles, atributos VDB necessários, manifests, Stage 3, arquivos K0/K1/K2 e chaveiros públicos. O inventário original fica fora do checkout. Chaves privadas, o backup original e os dados de autenticação não entram na extração dos binários.

## Executar a extração e a verificação

Monte uma lista ASCII com um caminho exato por linha a partir dos arquivos regulares de `inventario.txt`, sem o prefixo `./`. Com PowerShell interativo aberto no checkout, use as variáveis do ambiente de recuperação e aponte `$modules` para uma cópia de `zstandard` compatível com `$python`.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\build\audit-backup-windows.ps1 `
    -Archive $archive -InventoryDirectory $audit -Gpg $gpg -AskInConsole `
    -SelectionFile $selection -Python $python -PythonModules $modules
```

O extrator confere o SHA-256 do backup antes de ler a senha. Guarde o caminho `artefatos` exibido após a confirmação. Em seguida, use esse caminho em `$extracted` com o Git que contém o snapshot fixado em `$gentoo`. Forneça `gpgv`, o chaveiro público Gentoo `$keyring` e os fingerprints `$releaseSigner` e `$authSigner` verificados fora do backup. Para GnuPG MSYS, passe o caminho do chaveiro no formato `/c/Users/...`.

```powershell
$env:PYTHONPATH = $modules
$env:PYTHONUTF8 = '1'
& $python -B .\build\audit-recovered-inputs.py $extracted $gentoo `
    --gpg $gpg --gpgv $gpgv --keyring $keyring `
    --binhost-signer $releaseSigner --binhost-signer $authSigner `
    --inventory (Join-Path $audit 'inventario.txt')
```

Os relatórios `verificacao-distfiles.tsv` e `verificacao-gpkgs.tsv` ficam ao lado de `artefatos`. O segundo identifica instâncias por CPV, build ID, árvore, flags, hash e assinatura. Os percentuais do verificador usam o VDB arquivado como denominador. Calcule a cobertura da receita nova com o plano Portage.

## Aprovar reuso

- Valide os distfiles contra os manifests do snapshot Gentoo fixado em `manifests/gentoo-repository.lock` e os manifests próprios do PrataOS. Compare tamanho e hashes. Arquivos fora desses manifestos precisam de uma origem autenticada adicional.
- Use `build/audit-recovered-inputs.py` sobre a pasta marcada `EXTRACAO_VERIFICADA` e sobre um Git Gentoo que contenha o commit fixado. O verificador confere o Manifest interno de cada GPKG, a assinatura quando disponível e os atributos VDB. Use um chaveiro público Gentoo autenticado e a impressão digital do assinante oficial. Confirme os candidatos finais com o resolvedor Portage do host Gentoo.
- Preserve a origem por árvore. Target e Replay usam Zen 3 e os perfis registrados. Live e Recovery exigem seus próprios perfis genéricos. O cache `binpkgs-target` dentro da Live traz binários do Target e pode ajudar a restaurar esse perfil. Um CPV com várias cópias deve contribuir uma só vez para a cobertura de cada árvore. Um GPKG local com hashes internos válidos ainda precisa de procedência autenticada.
- Compare o SHA-256 de K0/K1/K2 com `manifests/fase-04-kernels-sha256.txt`. Verifique o Stage 3 com a assinatura destacada e a chave oficial ancorada de Release Engineering. Para NVIDIA, procure os módulos na imagem interna dos GPKGs e valide assinatura, versão e vermagic antes de aprovar o reaproveitamento. A configuração Personal Performance instala o userspace com `-modules` e faz o Kbuild NVIDIA numa etapa separada.
- Identifique o material GnuPG pela associação entre o keygrip do arquivo e o keygrip no chaveiro público original. Separe a chave de release GPG da identidade EFI e da identidade de assinatura de módulos. Associação por nome ou keygrip só comprova a referência. A disponibilidade para assinar depende de validação privada do material e dos certificados correspondentes.

O complemento operacional identifica `signing-keys.tar.gpg` como o backup separado que contém os pares EFI e de módulos. Confirme o manifesto externo e a correspondência dos pares com os certificados originais se o pacote for recuperado. Nenhum teste de firmware deve substituir a conferência dos certificados.

## Fila e previsão

1. Resolver Target, Live e Recovery no Gentoo com os conjuntos autenticados e registrar `make plan-packages` no mesmo RUN. Calcular o percentual como instâncias aprovadas para merge binário dividido pelas instâncias planejadas daquela árvore. O Replay deve reproduzir offline o VDB final do Target e interromper na primeira lacuna de binário. Registrar K3, módulos NVIDIA, componentes EFI e montagem das imagens à parte.
2. Se o K3 original continuar indisponível, compilar a baseline Zen 3 com as fontes e os patches fixados. Conferir Kconfig, kernelrelease e consultas da ABI. Compilar os módulos NVIDIA para o mesmo objeto de kernel se não houver módulos recuperados correspondentes. Usar as identidades originais para assinatura.
3. Compilar `app-admin/calamares-3.4.2-r2::prata-desktop` na Live genérica. Usar os GPKGs compatíveis do Qt6, KPMcore, linguagens e ferramentas. A revisão r1 preservada serve de referência para QA. A lista de dependências a compilar vem do resolvedor. Usar `MAKEOPTS="-j14"` e Portage `--jobs=1` para a janela autorizada.
4. Gerar Stage 4 e as ISOs no RUN imutável da receita, ou reempacotar se uma candidata assinada for recuperada e autenticada separadamente. O reempacotador exige um Target assinado anterior e um bundle Live autenticado com o Calamares r2.

Para planejamento inicial no Ryzen 7 5700X, com toolchain e dependências de Qt/KPMcore reaproveitadas, reservar **30–90 min para K3**, **2–10 min para NVIDIA** e **5–25 min para Calamares**. São faixas preliminares de parede, não tempos medidos nesta máquina. Excluem restauração, pacotes adicionais, geração de mídia e QA. A medição histórica de NVIDIA foi de aproximadamente 1 min 18 s no baseline documentado. O histórico de toolchain, Target e Live registra mais de 15 horas de intervalos cronometrados quando há fila de fontes extensa. Substituir as faixas por uma estimativa vinculada à fila antes de autorizar build. [Histórico de build](build-2026-12-09-10.md) · [NVIDIA](nvidia-rethunk.md)

O K3 usa `gentoo-sources-7.3.7`, `linux-7.3.tar.xz` e `genpatches-7.3-9` da árvore Gentoo fixada. A receita mescla o Kconfig K2, os fragmentos PrataOS e, quando necessário, o patch Zen 3. O Kbuild NVIDIA usa `NVIDIA-kernel-module-source-620.85.02.tar.xz`. Para o Calamares, confirme o tarball e o patch Gentoo contra o Manifest do overlay. Aplique o patch PrataOS da revisão r2 e preserve as USE flags da Live.

## Ambientes de build e homologação

- **Gentoo**. Use um host Linux AMD64 com AMD-V, Btrfs root:0700, pelo menos 180 GiB livres no início, 40 GiB de margem e 32 GiB de swap para o lançador. Instale os utilitários da [receita](reprodutibilidade.md), QEMU/KVM, OVMF Secure Boot e `swtpm` após aprovar a preparação do host. Comprove `/dev/kvm` antes de atribuir resultados a KVM. Pare se a identidade original de assinatura estiver indisponível.
- **VMware no Windows**. Use VMware Workstation Pro em VM descartável com UEFI, Secure Boot, 4 vCPU e 8 GiB de RAM inicialmente. Use disco virtual de 100 GiB para o ensaio Linux; use estados independentes, discos virtuais e vTPM nos cenários Windows 11. Conserve as bases de confiança Microsoft e use a confiança PrataOS original no firmware virtual. Guarde NVRAM e discos do cenário antes de alterar o firmware virtual. Verifique a rota de execução com o hipervisor do Windows ativo. Um Gentoo dentro do VMware só pode substituir o host KVM se a virtualização aninhada funcionar e o guest disponibilizar `/dev/kvm`.
- **QEMU/OVMF**. Use o lançador [de QA nativo](qa-instalador-nativo.md) em Linux. Faça evidência separada para VMware e QEMU. Em ambos, cubra [a matriz](qa-calamares.md), incluindo rEFInd automático, Windows 11 no mesmo disco e em discos separados e rejeições criptográficas.

Para a rodada VMware, crie um cenário por VM ou clone completo, com mídia autenticada no CD virtual e discos VMDK independentes. Antes de instalar, registre os identificadores dos discos dentro do guest, o estado do Secure Boot e as partições do Windows virtual. Para o primeiro boot, ejete a ISO, desligue a VM completamente e deixe o firmware chamar o rEFInd. Registre a entrada padrão e teste Windows e PrataOS em boots frios separados. Repita a rodada com as mídias negativas da matriz. Vincule a evidência do console, `BootOrder` e hashes da ISO ao SHA da candidata.

Para retomar o host físico após autorização, identifique o NVMe dedicado por modelo, número de série e capacidade no Linux temporário. Reconfirme que pertence ao plano aprovado. Isole o NVMe do Windows durante o particionamento e use uma ESP própria no NVMe Gentoo. Transfira os insumos autenticados para o Btrfs privado, valide o plano Portage e teste a possibilidade de usar KVM antes da reconstrução. Preserve Secure Boot, chaves de firmware e as opções de recuperação do Windows.

O preparo desses ambientes evita usar discos físicos em ensaios. Instalação do host Gentoo, alterações de partições, compilação e reconstrução de mídias aguardam autorização própria.
