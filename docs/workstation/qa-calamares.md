# Evidências de aprovação do Calamares

Use QEMU/OVMF e VMware em modo UEFI, com Secure Boot desativado, disco virtual vazio e NVRAM descartável. Registre commit, hash da ISO, hipervisor, resultado e evidências. Passe ao teste físico após validar o pendrive virtual, a instalação completa pelo Calamares e a primeira inicialização sem a mídia. O teste físico depende de autorização para o disco de destino.

| Cenário | Evidência exigida |
| --- | --- |
| Live | Iniciar em UEFI e confirmar dm-verity e verificação do Target pelo Calamares |
| Live gravada setor a setor | Apresentar a ISO híbrida como USB virtual no QEMU. Confirmar que a verificação de armazenamento passa e que a GPT é criada no destino descartável após a confirmação no Calamares |
| Interface | Captura por tela, incluindo resumo, resultado e teclado na sessão GNOME Wayland. Verificar `us+intl`, ABNT2, idioma, fuso e persistência após login |
| Disco vazio, área livre e manual | GPT antes/depois, ESP PrataOS, Btrfs, subvolumes, tamanho escolhido e hashes das partições preservadas |
| Substituição e redimensionamento | Substituir Linux em imagem descartável. Redimensionar ext4 e Btrfs separadamente, verificar conteúdo e recusar redimensionamento Microsoft |
| Primeiro boot | Remover a ISO, selecionar o disco UEFI instalado e confirmar acesso à sessão PrataOS usando o caminho padrão da ESP, com NVRAM descartável nova |
| Cancelamento e falhas | Comprovar disco idêntico antes da confirmação. Após a primeira escrita, provocar falha em VM e verificar erro visível, limpeza e indicação do estado parcial |
| Integridade | Confirmar rejeição de payload inválido e imagem protegida por dm-verity corrompida |
| Hardware | Registrar firmware, BitLocker e carregamento e estabilidade dos módulos NVIDIA na RTX sob autorização própria |

## VMware Workstation

Crie uma VM descartável e conecte a ISO como DVD virtual. Configure o `.vmx` com:

```ini
firmware = "efi"
uefi.secureBoot.enabled = "FALSE"
```

Após a tela de conclusão do Calamares, desligue a VM, desconecte o DVD virtual e inicie pelo VMDK. Confirme que a conta criada no Calamares abre a sessão GNOME.

## Verificação do disco Windows virtual em uma rodada futura

Use uma sobreposição descartável com a imagem da instalação Windows de referência como base direta. Antes da instalação, verifique a sobreposição vazia com `pristine`. Desligue a VM após instalar o PrataOS e confira com `shared` para um disco compartilhado ou `pristine` para discos separados. Faça essa comparação antes de iniciar o Windows na sobreposição.

```bash
python3 tests/personal/qa-windows-overlay.py qemu-img "$WINDOWS_BASE" "$WINDOWS_OVERLAY" pristine
python3 tests/personal/qa-windows-overlay.py qemu-img "$WINDOWS_BASE" "$WINDOWS_OVERLAY" shared
```

O verificador exige imagens virtuais regulares, GPTs primária e de backup correspondentes e as quatro partições do Windows. Ele compara as entradas GPT e os bytes das partições Windows nos intervalos gravados na sobreposição. Os demais intervalos são lidos da própria base autenticada. No cenário compartilhado também exige a ESP FAT32 e a raiz Btrfs adicionadas. Registre o SHA-256 da base uma vez e proteja-a contra escrita durante todos os casos.
