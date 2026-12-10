# Plano de dual boot independente — rEFInd

**Decisão do operador em 10/12/2026. Estado: planejado, não executado.** Após produzir e validar as duas ISOs, o operador pretende realizar instalações limpas de Windows e PrataOS, com Windows padrão e PrataOS como segunda entrada no rEFInd. A receita do candidato permanece com GRUB; rEFInd será configurado após as instalações, sem recompilar o target.

## Arquitetura pretendida

```text
UEFI / BootOrder
  └── rEFInd (ESP do PrataOS, proposta)
      ├── Windows (padrão) → Windows Boot Manager → Windows
      └── PrataOS         → GRUB → K0/K3 e initramfs
```

Preferir um disco físico para cada sistema, com GPT e ESP própria. Atribuição exata dos discos e tamanhos ainda depende de inventário atualizado e confirmação. A independência reside nos carregadores/ESPs de cada SO, não em duplicar rEFInd; se o disco que o contém falhar, a UEFI precisa conseguir selecionar diretamente o outro carregador. O hook de instalação atual usa GRUB fallback sem alterar NVRAM, portanto a entrada Linux direta precisa ser testada. Não remover GRUB, K0 ou o Windows Boot Manager. O menu GRUB continuará oferecendo a rota de recuperação do Linux.

## Sequência e critérios

1. Antes de qualquer formatação, exportar **para armazenamento externo** a ISO Live, ISO Recovery, Stage 4, manifestos/assinaturas, binpkgs, kernel, logs, documentação e backups pessoais; verificar hashes e recuperação. Guardar acesso à chave pública e à mídia de instalação Windows. Confirmar os dados de Jogos e outros volumes que seriam apagados. A intenção de formatar não autoriza um comando destrutivo sem confirmação do plano concreto.
2. Homologar Live/Recovery e instalação offline em VM UEFI com discos separados. Validar payload assinado e o caminho K0 antes da escrita física. O target é Zen 3; não instalar em CPU incompatível.
3. Instalar Windows em UEFI/GPT, preferencialmente com o disco Linux desconectado. Confirmar que sua ESP e boot funcionam isoladamente. Salvar a chave de recuperação BitLocker, caso ativo, em local seguro.
4. Instalar PrataOS com Calamares no disco Linux confirmado, preferencialmente com o disco Windows desconectado. Não usar o modo de disco vazio em disco com dados que devam ser mantidos. Validar GRUB e K0/K3 com o disco Windows ausente.
5. Reconectar discos. Identificar ESPs por PARTUUID e caminhos EFI reais. Verificar estado de Secure Boot, assinatura/confiança do rEFInd e política BitLocker antes de alterar BootOrder. Não desativar proteções automaticamente. Instalar rEFInd separadamente do GRUB, registrar entrada NVRAM e selecionar como primeira opção somente com autorização específica.
6. Configurar duas entradas manuais de rEFInd, em ordem Windows/PrataOS, apontando para ESPs e executáveis EFI efetivos. Restringir autodetecção se necessário para evitar duplicatas. Windows como default; timeout de 5 s é a proposta, ainda ajustável pelo operador. Não usar caminhos ou IDs inventados. Conferir `refind.conf` da versão instalada antes da configuração.
7. Testar cold boot, seleção manual dos dois SOs, timeout padrão Windows, escolha direta de ambos pela UEFI e remoção lógica/física de cada disco em ensaio autorizado. Verificar recuperação após atualização Windows/Linux e persistência de BootOrder; manter plano de retorno e backup das ESPs.

## Limites

Nenhuma ação de formatação, modificação de ESP, NVRAM, Secure Boot, BitLocker ou reinício foi realizada neste plano. A ISO de instalação continua usando K0/GRUB, não rEFInd. O layout de disco e a política de segurança serão definidos antes de comandos concretos. Ver também [QA](qa.md) e [contrato de armazenamento](../contrato-armazenamento-recuperacao.md).

A receita opcional de Secure Boot usa rEFInd e UKIs, com UKI K0 direta para recuperação. Siga os critérios adicionais de preservação de chaves e verificação do Windows. [Secure Boot](secure-boot.md)
