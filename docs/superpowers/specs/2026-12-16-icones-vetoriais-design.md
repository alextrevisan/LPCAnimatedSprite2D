# Ícones vetoriais na árvore de partes

**Intenção:** tornar as categorias da árvore "Todas as partes" reconhecíveis num relance, como no mockup de referência. Hoje são miniaturas de sprites a 22 px, quase iguais entre si.

**Design**
- Um SVG por categoria em `addons/LPCAnimatedSprite/icons/`, grid 16x16, silhueta branca; a cor vem de `set_icon_modulate` (cinza-claro normal, `69dfd2` equipado).
- Subgrupos herdam o ícone da categoria, salvo os que têm SVG próprio (espada, maça).
- Categoria desconhecida usa ícone genérico.
- Janela "Equipados" e cards continuam com os sprites reais.
- A árvore deixa de gerar miniaturas.

**Fora do escopo:** chips no topo, prévia em 4 direções, spritesheet.

**Abordagens:** SVGs próprios (escolhida); vetorizar sprites (ilegível a 22 px); pacote pronto (não cobre as partes LPC e adiciona licença).

**Validação:** `tests/picker.gd` e screenshot no Godot.
