# LPCAnimatedSprite2D · Godot 4.4+

Build a character from slots in the editor. Each node animates the body and keeps every piece on the same frame. A weapon can have layers behind and in front of the body and use larger frames during an attack.

![LPC tab with a character in the Godot editor](docs/images/build.png)

- Build characters from the whole [Universal LPC](https://github.com/LiberatedPixelCup/Universal-LPC-Spritesheet-Character-Generator) library, with live preview and palette colors.
- Change clothes, hair, armor and weapons by code while the game runs. The animation does not stop.
- Download the library once. It works in the editor and in the exported game.

## Quick tutorial

### 1. Install

Copy `addons/LPCAnimatedSprite` to your project and enable **LPCAnimatedSprite** in Project → Project Settings → Plugins. The plugin works with Godot 4.4 and later.

### 2. Add the node

Add an **LPCAnimatedSprite2D** to your scene, name it `Player` and click **Build LPC Character** in the Inspector.

<img src="docs/images/inspector.png" width="380" alt="Build LPC Character button in the Inspector">

### 3. Download the library

In the **LPC** tab, click **Download LPC**. The file has about 145 MB. When it ends, the button changes to **Universal LPC** and the parts appear in the tree.

### 4. Build the character

Start with **Body → Base Body** and **Head → Head Shape**. Then choose hair, clothes and weapons. Click a section, such as **Armor**, to see all its pieces. Pick colors below the gallery and check the four directions in the preview.

![Armor section with all its pieces](docs/images/section.png)

Click **Apply** to send the character to the scene.

### 5. Animate it

```gdscript
extends Node2D

@onready var player: LPCAnimatedSprite2D = $Player

func _process(_delta: float) -> void:
    var move := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
    var facing := player.direction
    if move:
        if absf(move.x) > absf(move.y):
            facing = "east" if move.x > 0 else "west"
        else:
            facing = "south" if move.y > 0 else "north"
    var action := "walk" if move else "idle"
    if action != player.current_animation or facing != player.direction:
        player.play_animation(action, facing)
```

### 6. Change equipment during the game

```gdscript
func _on_loot_found() -> void:
    player.recolor("hair", "ulpc/blue")
    player.wear("armour", "torso_armour_plate")
    player.wear("shield", "shield_crusader")
    player.wear("hat", "hat_helmet_barbuta")
```

![The same character after each call](docs/images/runtime.png)

That is all. See [The whole library in the game](#the-whole-library-in-the-game) for save files, inventories and loading screens.

## Try the example

Open this project and press F5. In `example_assets/multipart.tscn`, the player and the NPC start from `knight.tres`. The buttons swap the player's sword, mace, shield and armor.

## Editor reference

### Open the catalog

- **Download LPC** requests from GitHub the ZIP of the master branch of the [ULPC generator](https://github.com/LiberatedPixelCup/Universal-LPC-Spritesheet-Character-Generator). The progress shows the MB received and the total when the server reports it. The file is stored at `user://Universal-LPC.zip`, and the button then opens that local copy.
- **Open ZIP…** accepts the repository file without extracting it. The editor indexes the definitions and reads images on demand. Saving a preset embeds the selected textures. To keep editing on another machine, open the same catalog there.
- **Folder…** accepts a folder in `res://` with `sheet_definitions/`, `spritesheets/` and, for color changes, `palette_definitions/`. Keep the relative paths. The `example_assets/ulpc` folder is a minimal example.

### Build and preview

1. Choose the body type and a part in the tree. The parts are grouped in sections such as **Body**, **Hair**, **Clothing** and **Armor**. Click a section to see all its pieces. Layers that complete a piece, such as **Wing Dots** or **Hat Trim**, are inside it. The search covers the whole catalog. The slots are the `type_name` values of the JSON files, and the list depends on the PNGs available for the chosen body.
2. Click the thumbnails. Open **Equipped** to see the current pieces in a floating window. Click the name of a piece to edit it or **×** to remove it. Changing the body removes incompatible pieces from the preview.
3. Choose the color channel in the center area. **Sync skin tone** applies the palette to every compatible part, including face, ears and nose. Changing a piece keeps the tint and the compatible color channels. The eye color is the second channel of the human head. The free color picker applies an extra tint.
4. In the preview, choose the action and click a direction. Use + and − to zoom. Click a frame to pause on it.
5. **Apply** registers an undoable operation in the scene. **Revert** reloads the node. **Save piece…** and **Save preset…** write independent files. The preview keeps a texture cache (about 64 MiB) and compresses the images only when you apply or save. Use **Import…** to open a preset or a `character.json`. Apply or save before you change the selected node.

The tree uses the monochrome vector icons in `addons/LPCAnimatedSprite/icons`. Equipped parts are cyan. The icons of the gallery and of the **Equipped** window are generated in the background from the sprites. The plugin combines the layers, crops the visible area and uses a head as reference for face details. Pieces without a readable image get a generic icon.

The layer order follows `zPos` and stays inside the character.

The small bar at the top shows background loading. You can keep browsing. If you change the same piece several times, the last choice wins. Wait for the preview to update before you apply or save.

## The whole library in the game

After you click **Download LPC**, every piece is available in the editor and in the game, for all bodies and colors. You do not need to save presets or extract the ZIP.

```gdscript
func _ready() -> void:
    await LPC.ready_library()                  # optional, in a loading screen
    LPC.preload_items({"weapon": ["weapon_sword_longsword"]})   # optional, for nearby loot

func on_loot(slot: String, id: String) -> void:
    $Player.wear(slot, id)                     # does not stop the animation
```

| Code | What it does |
|---|---|
| `player.wear("weapon", "weapon_sword_longsword")` | Equips the piece. It also accepts a variant and colors: `wear(slot, id, "brown", {"hair": "ulpc/blue"})` |
| `player.unequip("weapon")` | Removes the piece |
| `player.recolor("hair", "ulpc/blue")` | Changes the palette color. The skin (`body`) changes on every part |
| `player.get_outfit()` / `player.wear_outfit(data)` | Stores and restores the character. The result can be saved as JSON |
| `await LPC.list("hair", "female")` | Lists the pieces: `id`, `variant`, `label`, `slot`, `group` |
| `await LPC.icon("weapon", id)` | Picture for the inventory |
| `await LPC.colors("hair", id)` | Colors accepted by the piece |

The `id` values are the file names in `sheet_definitions`. The slots are the `type_name` values, for example `armour` for **Body Armor**. A piece in memory changes in the same frame. The others are read in the background and appear as soon as they are ready. If the same slot changes several times, the last request wins. Use `await player.wear(...)` to know whether the piece exists. Skin, eyes and hair keep their color when a piece changes. The tint of `tint_slot` is not passed to the new piece.

An empty node starts with the male body. For another body, use `wear_outfit({"body_type": "female", "slots": {"body": {"id": "body"}}})` and then `wear`.

A piece with all its actions uses up to about 16 MB of video memory. Characters that wear the same piece share the texture. `LPC.cache_mb` (256) limits the pieces kept while nobody wears them. `LPC.actions = ["walk", "idle", "slash"]`, set before the first piece is loaded, loads only the actions that the game uses.

### Export and credit

The exported game includes the library (about 140 MB). To use only presets, turn off **lpc/include_library** in the export options. To use another ZIP, change `lpc/library_path` in the project settings. A folder opened with **Folder…** is only for the editor.

Whoever publishes the game must credit the artists and follow the licenses, which vary by piece (OGA-BY, CC-BY, CC-BY-SA, GPL, CC0). **Credits…** writes authors, licenses and links to `res://CREDITS-LPC.md`. In the game, `await LPC.credits()` returns the same text.

## Swaps with presets

The game can use presets without reading the catalog.

```gdscript
extends Node2D

const BASE := preload("res://example_assets/knight.tres")
const MACE := preload("res://example_assets/mace.tres")

func _ready() -> void:
    var player: LPCAnimatedSprite2D = $Player
    var npc: LPCAnimatedSprite2D = $NPC
    player.appearance = BASE
    npc.appearance = BASE
    player.play_animation("walk", "east")
    player.equip_from("weapon", MACE)
    player.unequip("shield")
    npc.tint_slot("hair", Color("dea266"))
```

Each operation creates an appearance for the changed node. Treat `appearance.slots` as read-only. Changing that dictionary directly can affect other NPCs. A swap keeps the SpriteFrames of the body, the frame, the progress and the pause. Use the `appearance_changed` signal to update the inventory.

For a single atlas use `set_slot("hair", texture)`. For a custom piece use `equip("cape", [{"texture": back, "z": 5}, {"texture": front, "z": 85}])`. A layer also accepts `{"sheets": {"walk": walk_texture}, "z": 60}` or `{"action": "slash", "texture": slash_texture, "size": 192, "z": 150}`.

To change several slots at once, use `with_slots`. The node is rebuilt only once, and an empty array removes the piece:

```gdscript
player.appearance = player.appearance.with_slots({"weapon": sword, "cape": cape, "shield": []})
```

## Actions, speed and attacks

By default every action repeats, except `hurt`. List in `play_once` the actions that must end. They stop on the last frame and emit `animation_finished`. `action_speeds` changes the pace of each action, and `speed_scale` stays free for the game. Both are also in the Inspector. Assign a new value to change them.

```gdscript
func _ready() -> void:
    player.play_once = ["hurt", "slash", "shoot"]
    player.action_speeds = {"idle": 0.6, "shoot": 2.0}
    player.animation_finished.connect(func() -> void: player.play_animation("idle", player.direction))
```

`player.get_action_duration("slash")` returns the seconds of an action. Without the images, as in a server, it comes from the frame tables. The only difference is a body without an idle sheet: its `idle` has 1 frame, and the table has 3. `play_animation` can be called before the character has a body: the latest request is played when the body arrives.

## Your own sheets and palettes

These tools work with textures of your project and do not open the library.

```gdscript
const Palette := preload("res://addons/LPCAnimatedSprite/LPCPalette.gd")
const Pose := preload("res://addons/LPCAnimatedSprite/LPCPose.gd")

var colors := Palette.ramp_map(["1d131e", "867e7f"], ["4f2313", "bf8200"])   # dark to light
var bronze := Palette.recolored(steel_texture, colors)      # equal requests share the texture
var picture := Pose.picture(parts, "idle", "south", colors)   # an Image, for an inventory icon
```

| Code | What it does |
|---|---|
| `Palette.ramp_map(source, target, aliases)` | Colors of one ramp to another. `aliases` has extra tones of the art: `{"a02600": 2}` |
| `Palette.recolored(texture, colors)` | Recolored copy, kept while somebody uses it |
| `Pose.picture(parts, action, facing, colors)` | First frame of a piece in one image, with its tint, or `null` |
| `Pose.layers(parts, action, facing, colors)` | The same, one image per layer: `[{z, image}]` |
| `player.get_drawn_layers()` | What is on the screen now, from back to front: `[{texture, region, tint, behind}]` |

## Formats and limits

- The sample has 23 definitions, 72 PNGs and palettes. It covers the male body, walk, idle, attack and one tool sequence. See the [credits and licenses](example_assets/ulpc/CREDITS.md).
- The catalog accepts one PNG per action, such as `male/walk.png` and `walk/longsword.png`. Without definitions, use one folder per slot, such as `body/base.png` and `hair/plain.png`, with LPC atlases of 64 px cells, at least 13 columns and 21 rows. A composed PNG works as a single base.
- The `character.json` importer looks up each item by name and variant and then by the layer path. Missing items are left out. Old files may need manual color changes.
- The editor applies local ramps per material and replaces the exact source colors. Palettes shared between materials and aliases of old versions can differ from the website.
- Special actions use cells of 64, 128 or 192 px and depend on the source action of the body. Pieces without idle use the first walk pose, also when their walk uses cells of 128 or 192 px. In other actions, layers without a matching frame are hidden.

## Upgrade from plugin version 4.4

Plugin version 4.8 removes the old way to load sheets: `spritesheets_path`, `animation_data`, `LPCAnimationData`, `LPCAnimationDataBase` and `LPCAnimationDataSingleSprite`. Nodes that used them appear empty until you give them an appearance:

- Rebuild the character in the **LPC** tab, or use **Import…** with the `character.json` exported by the generator.
- To keep a combined sheet, call `set_slot("body", preload("res://single.png"))`.
- Custom layouts, such as Sprout Lands, are no longer supported. Stay on plugin version 4.4 for them.

`play_animation("walk", "south")` and the animation names did not change.

## Image credits

The screenshots use art from the Universal LPC library. See the [authors and licenses](docs/images/CREDITS.md).

## Test

```sh
godot --headless --import
godot --headless --script tests/multipart.gd --quit-after 30
godot --headless --script tests/runtime.gd --quit-after 3000
godot --headless --script tests/zip.gd --quit-after 30
godot --headless --script tests/game.gd --quit-after 3000
godot --headless --editor --script tests/picker.gd --quit-after 60000
```

To measure swaps in microseconds, run `godot --headless --script tests/benchmark.gd --quit-after 30`. To include reading a ZIP, add `-- /path/to/catalog.zip`.

The tests must print `PASS multipart`, `PASS runtime`, `PASS zip`, `PASS game` and `PASS picker`.
