# Biblioteca LPC completa no jogo

**Intenção:** o autor baixa a biblioteca uma vez e, durante o jogo, qualquer peça pode ser equipada por código (loot, loja, tela de criação) sem espera perceptível.

**Decisões do usuário:** biblioteca inteira no jogo exportado por padrão; trocas por código; quem publica o jogo credita os autores.

**Design**
- `LPCZip.gd` lê o mesmo ZIP no editor e no jogo. Nada é descompactado em `res://`.
- `LPC` (classe global estática): `ready_library`, `list`, `icon`, `colors`, `preload_items`, `credits`. Uma fila em segundo plano; cache com limite em MB e texturas compartilhadas entre personagens.
- `LPCAnimatedSprite2D`: `wear`, `recolor`, `get_outfit`, `wear_outfit`. Peça em cache troca na hora; senão troca ao ficar pronta, e o último pedido do slot vence.
- Pele, olhos e cabelo mantêm a cor ao trocar de peça; os demais materiais não.
- Exportação: opção `lpc/include_library` (ligada). Inclui só imagens, definições, paletas, licença e créditos.
- Botão **Créditos…** grava um Markdown com autores, licenças e links.

**Abordagens:** ler o ZIP no jogo (escolhida); gerar `.tres` de peças marcadas (exige prever o que será usado); descompactar em `res://` (88 mil importações).
