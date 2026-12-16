# Veiled

Contexto do Veiled: utilitário macOS que mantém artefatos de desenvolvimento fora dos backups do Time Machine, composto por app de barra de menus, CLI embutida no bundle e LaunchAgent diário.

## Language

### Assinatura e distribuição

- **Developer ID:** a identidade de assinatura da Apple que autoriza um software a ser distribuído fora da App Store. _Avoid_: conta de desenvolvedor.
- **Notarização:** a aprovação da Apple sobre um app assinado com Developer ID, exigida para distribuição fora da App Store. _Avoid_: validação, certificação.
- **Assinatura EdDSA:** a assinatura própria do Sparkle que autentica o arquivo de atualização, independente da Developer ID. _Avoid_: assinatura de código.

### Estados dos processos

- **App sem janela:** o app em execução que não exibe janela, presente apenas como ícone na barra de menus. _Avoid_: app fechado, app de fundo.
- **App encerrado:** o app fora de execução; nem o popover nem o dashboard existem nesse estado. _Avoid_: app oculto.
- **Executável do LaunchAgent:** a CLI embutida no bundle enquanto executa o scan diário iniciado pelo launchd. _Avoid_: daemon, serviço.

### Estados de uma exclusão

- **Registrado:** exclusão sob rastreio do Veiled, com caminho e bytes poupados no registro gerenciado. _Avoid_: excluído.
- **Excluído do Time Machine:** caminho com o atributo de exclusão presente e respeitado pelo backup. _Avoid_: ignorado.

### Pasta e backup

- **Fora do backup (Out of backup):** o estado de uma pasta que o Time Machine não copia. _Avoid_: removida do backup, excluída do backup.
- **No backup (In backup):** o estado de uma pasta que o Time Machine copia normalmente. _Avoid_: incluída no backup.
- **Saiu do backup (Excluded from backup):** o evento de um scan que deixa uma pasta fora do backup, qualquer que seja o estado anterior dela. _Avoid_: removida do backup, reaplicado, re-excluído.
- **Entrou no backup (Included in backup):** o evento de um scan que deixa uma pasta no backup. _Avoid_: voltou ao backup, devolvida ao backup, returned to backup, restaurado.
