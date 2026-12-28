# Recursos que um jogo precisava contornar

**Intenção:** o jogo Arret Online (`~/Documents/GitHub/tba`) usa o plugin com folhas próprias, sem a biblioteca ZIP. Tudo que ele fazia por fora para contornar o plugin virou recurso do plugin, sem quebrar quem já usa a 4.8.0.1.

**Estado:** implementado e testado no jogo e copiado para cá. Versão 4.8.0.2 na branch `release/4.8.0.2` (o workflow publica ao ver uma versão nova na `main`).

## O que mudou

| Contorno no jogo | Recurso no plugin |
|---|---|
| `animation_looped` reemitido como `animation_finished` para saber o fim do golpe | `play_once` (padrão `["hurt"]`, igual a antes) |
| `speed_scale` trocado a cada animação | `action_speeds` |
| Tabela à mão com a duração de cada golpe em ms | `get_action_duration()` e `LPCPose.seconds()` |
| `if is_node_ready()` antes de `play_animation`; animação perdida se a aparência chegasse depois | `play_animation` guarda o último pedido enquanto não há corpo |
| 54 PNGs `idle_128`/`idle_192` fabricados no build, só para o arco aparecer parado | peça grande que só tem `walk` fica na 1ª pose dele, como as de 64 px |
| `LPCAppearance.slots` montado à mão para trocar várias peças de uma vez | `LPCAppearance.with_slots()` |
| `int()` em cada `z`/`size` lido de JSON | `equip` e `with_slots` aceitam número de JSON |
| Cache fraco de texturas recoloridas e mapa de cores próprios | `LPCPalette.recolored()` e `ramp_map()` com `aliases` |
| Ícones e miniaturas recompondo camadas por conta própria | `LPCPose.layers()` e `picture()` |
| Teste lendo `_active_layers` | `get_drawn_layers()` (a prévia do editor também usa) |
| Cópia do plugin alterada para o editor headless não reter controles | alteração trazida para cá (`LPCAnimatedSprite.gd`, `CharacterPicker.gd`) |

`LPCPose.gd` é a única casa da regra "qual folha e linha a peça mostra": o nó e as imagens paradas usam a mesma função.

## Compatibilidade

- Assinaturas públicas iguais. `LPCPalette.recolor` virou estática; chamar pela instância continua funcionando.
- **Muda o desenho em dois casos:** peça de 128/192 px só com `walk` passa a aparecer no `idle` (antes sumia; quem traz `idle` próprio não muda), e uma animação pedida antes de haver corpo passa a tocar quando ele chega (antes era ignorada).

## Verificação

- Aqui: `runtime` (novo), `multipart`, `zip`, `game` e `picker`, no Godot 4.8 e no 4.4.1. O `picker` precisa do binário do `.app`; pelo `godot` do Homebrew ele cai com signal 11, também sem estas mudanças.
- No jogo: cerca de 28 mil registros de camadas, ícones, miniaturas e cores iguais antes e depois, uma captura renderizada idêntica pixel a pixel, a suíte inteira e os checks cliente-servidor.
- `benchmark`: trocar uma peça foi de ~31 para ~41 µs; avançar quadro não mudou (3 µs).
- Rodar `--editor` neste repositório reescreve `project.godot` (4.4 → 4.8): teste numa cópia ou desfaça.

## Falta

1. Publicar a release (merge na `main`). Depois, o jogo troca a cópia dele pela release; `tools/test_lpc_plugin.gd` do jogo fixa a versão em `PLUGIN_VERSION`.

## Candidatos, não feitos

- **Expressões do rosto:** 12 definições (`head/faces/face_*.json`) usam `${head}` com `replace_in_path`. O catálogo não expande e as descarta. É um dos motivos de o jogo não usar a biblioteca.
- **Corpos `skeleton` e `zombie`:** existem em `spritesheets/body/bodies`, mas não em `LPCCatalog.BODIES`.
- **Bichos com outra grade** (galinha, urso, morcego): o jogo tem `critter_sprite.gd`. O plugin tirou layouts próprios na 4.8 de propósito.
