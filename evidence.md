# Web: discussões de código salvas na revisão

App e servidor reais, dados sintéticos, perfis descartáveis, Chrome 159.0.8154.113. Sem interceção de pedidos nem troca de cabeçalhos.

- main: `f466682a`
- final: `d6185516` (merge de main no branch)
- sem a correção: `d6185516` com `4be30583` revertido em apps/web

| Verificação | Resultado |
| --- | --- |
| main | Só contagens (`01`); POST /review/details dá 404 |
| Abrir sem confirmar | Nenhum pedido (`04`) |
| Nome do próprio ficheiro num comentário | Aparece sem a correção (`02`), escondido no final (`06`) |
| Caminho num follow-up | Aparece sem a correção (`03`), escondido no final (`05`) |
| Editar um comentário | 303, gravado (`07`, `host-state-after.json`) |
| Gravar de uma aba desatualizada | 409, não gravado (`08`) |
| Dispensar e reabrir | 303 e 303 (`09`, `10`) |
| Testes de apps/web | 114 passam (`test-merged.txt`) |

`test-before-fix.txt` é da primeira prova, antes do merge de main.

## Gravação recusada mantém o texto (4e3829f8)

As imagens 01 a 10 são de d6185516. As 11 a 14 comparam d6185516 com 4e3829f8. A `08` mostra a página de recusa antiga; a atual é a `12`.

| Recusa | Antes | Depois |
| --- | --- | --- |
| 409, aba desatualizada | Texto perdido (`11`) | Texto devolvido (`12`) |
| 422, texto cita o próprio ficheiro | Texto perdido (`13`) | Texto devolvido (`14`) |

Pedidos: `refused-save-posts.txt`. Testes: `test-draft-before-fix.txt` (3 falham) e `test-draft-after-fix.txt` (116 passam).
