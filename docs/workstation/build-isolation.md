# Isolamento e bootstrap do Personal Performance

## Correções realizadas

- Substituição de setpriv por capsh.
- Preservação das nove restrições de capabilities.
- Isolamento externo de montagem, PID e IPC.
- Download online e compilação offline.
- Desativação dos três sandboxes internos incompatíveis.
- Preservação de sandbox, usersandbox e userpriv.
- Correção das permissões do resolv.conf para 0644.
- Aceitação específica da licença redistribuível do firmware.
- Correção das dependências NVIDIA multilib.
- Bootstrap Rust-bin 1.98.1 para Rust 1.99.1.
- Máscara do Rust-bin 1.99.1 no target e replay.
- Reprodução offline pela lista exata de CPVs.

## Validação experimental

GNU bc 1.08.2 compilado offline em 8,952 segundos.
Binpkgs GPKG gerados e instalados no replay offline.
Comparação SHA256 sem divergências reportadas.
Propriedade dos executáveis confirmada.

## Limitações e pendências

- Isolamento externo não equivale integralmente
  aos sandboxes individuais do Portage.
- Compilação integral ainda não validada.
- Remoção posterior dos compiladores Rust-bin.
- Verificação integral do replay.
- Avaliação dos avisos NVIDIA RETHUNK.
