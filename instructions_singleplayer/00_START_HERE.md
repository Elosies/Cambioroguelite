# Cambio Roguelite — Singleplayer Build Guide

This course shows you how to build **only the singleplayer game**: a Balatro-style roguelite
around the card game Cambio. You do not need the network server, lobbies or bots.

It is written for someone who **knows Python well** and **knows a little GDScript**.
Every chapter compares GDScript with the Python you already know.

> There is a second course in `../instructions/` that builds the online multiplayer version.
> Some parts are the same for both (the 3D room, the cards, the shader, the sound).
> When a part is the same, this guide **links to the original chapter** instead of copying it.
> It also says what to leave out, which is usually the networking.

---

## What you will build

```
MENU ──NEW RUN──> RUN HUB ──PLAY──> 3D TABLE ──game over──> RUN HUB ──> SHOP ──> ...
```

* **A run** is made of **stages** (8 stages, then optional endless mode).
* **Each stage has 3 phases:**
  1. **Qualifier**: play 3 solo games. Your *combined* score must stay at or below a threshold.
  2. **Tourney**: play against 3 AI opponents. After each game, the player with the highest score is eliminated. Survive 2 rounds.
  3. **Boss**: a best-of-5 match against a boss that **cheats** (it peeks extra cards, steals cards, and so on).
* **After each phase** you visit a **shop**. You can buy:
  * **charms**: passive effects such as +2 turns
  * **items**: one use in a game, such as peeking at a card
  * cards for your deck

  You have at most **5 slots** for charms and items.
* **After the boss** you visit the **Black Market**. Here you can put **spells** on your cards, for example:
  * an anchored card can't leave the opponent's hand
  * matching a card with Bounty takes 3 off your score
* You always have **limited turns**. You start with **1 life**. Failing a phase costs a life and you replay that phase.
* There is a **character menu** with 4 character slots and modular hats.

---

## Architecture

```mermaid
flowchart LR
    Menu[menu.gd<br/>new run / continue / character] -->|Run.new_run| Run
    subgraph Autoloads
        Run[Run<br/>run.gd<br/>state machine + save]
        Sfx[Sfx]
        Cos[Cosmetics]
    end
    Run -->|creates| Game[CambioGame<br/>pure rules]
    Run -->|creates| AI[CambioAI x N]
    AI -->|reads| Game
    Run -->|view dict + signals| Table[game.gd<br/>3D table]
    Table -->|send_action| Run
    Run -->|changed signal| Hub[run_screen.gd<br/>hub, shop, market]
    Hub -->|buy / start_game| Run
    Data[(RunData<br/>constants)] -.-> Run
    Data -.-> AI
    Data -.-> Hub
```

The core idea in Python terms:

| Piece | Job | Python analogy |
|---|---|---|
| `CambioGame` | The rules of **one game**. No graphics, no timers. | A plain class like `class Game:` that you could unit test |
| `CambioAI` | Chooses moves for one computer seat | A strategy object with `decide(game) -> (action, card)` |
| `Content` + `RunData` | All content as data (charms, items, spells, cheats, stage effects, bosses, each with its `effects`) plus constants and the difficulty curve | A `constants.py` full of dicts / a JSON config |
| `EffectStack`, `Triggers`, `ScoreRules` | Generic engines that interpret the `effects` of content | A small plugin system |
| `Run` (autoload) | The whole **run**: phases, gold, shop, saving | A module-level singleton, like `import run` |
| `game.gd` | Draws the table and turns clicks into actions | The "view" in MVC |
| `run_screen.gd` | Hub between games: results, shop, market | Another view |

**The golden rule:** the screens never change game state directly.
They call a function on `Run`, such as `Run.buy(2)` or `Run.send_action("draw")`.
Then they redraw when `Run` emits a signal. It is like a tiny Redux or MVC.

---

## Chapters

| # | File | What you learn | Reuses from `../instructions/` |
|---|------|----------------|-----------------|
| 00 | this file | Overview | |
| 01 | [GDScript for Python developers](01_gdscript_for_python_devs.md) | Syntax side by side, nodes, signals, autoloads | 01 |
| 02 | [Project setup](02_project_setup.md) | Folders, autoloads, boot scene. No server. | 02 (trimmed) |
| 03 | [The rules engine](03_rules_engine.md) | `CambioGame` plus the singleplayer hooks (mods, spells, turn limits) | 03 |
| 04 | [Testing the rules](04_testing_the_rules.md) | Headless tests, like pytest | 04 |
| 05 | [Content as data](05_content_as_data.md) | `Content`/`RunData`: charms, items, spells, cheats, stage effects, bosses, effect reference, difficulty | — |
| 06 | [AI opponents](06_ai_opponents.md) | `CambioAI`: memory, decisions, personalities | — |
| 07 | [The Run: state and saving](07_run_state_and_saving.md) | One dict as the save file, seeded RNG, stage/phase flow | — |
| 08 | [Playing a local game](08_playing_a_local_game.md) | `start_game`, the AI loop, the "view" | — |
| 09 | [Results and progression](09_results_and_progression.md) | Qualifier, tourney, boss logic, lives, victory | — |
| 10 | [Shops and the Black Market](10_shops_and_market.md) | Offers, buying, selling, spells, rerolls | — |
| 11 | [The hub screen](11_hub_screen.md) | `run_screen.gd`: building UI in code | 06 (UiStyle) |
| 12 | [The 3D table](12_table_client.md) | `game.gd` driven by `Run` | 07, 08, 09, 10, 11, 12 |
| 13 | [Menu and characters](13_menu_and_characters.md) | Solo menu, cosmetics, characters, hats | 06 |
| 14 | [Balancing with simulations](14_balancing_and_simulation.md) | Headless runs, autopilot, calibration | — |
| 15 | [Export](15_export.md) | Shipping a Windows build. No server needed. | 14 (trimmed) |
| 16 | [Recipes and cheat sheet](16_recipes_and_cheatsheet.md) | "How do I add a new X?" | 15 |

### Suggested order

* **Must read, in order:** 01 → 02 → 03 → 05 → 07 → 08. After these you have a working run, even with ugly screens.
* **Then:** 06 (smarter AI), 09, 10, 11.
* **Visual polish:** 12. It mostly points at the original course.
* **Any time:** 04 and 14 (tests), 13 (menu), 16 (recipes).

---

## How the files map to chapters

```
project.godot                 ch 02
scenes/boot.tscn  boot.gd     ch 02
scenes/menu.tscn  ui/menu.gd  ch 13
scenes/run.tscn   run/run_screen.gd   ch 11
scenes/game.tscn  game/game.gd        ch 12
scripts/
  core/cambio_game.gd    ch 03   rules (shared with multiplayer)
  run/run_data.gd        ch 05   content tables
  run/cambio_ai.gd       ch 06   computer players
  run/run.gd             ch 07-10  the run autoload
  ui/style.gd            ch 11   shared UI helpers
  cosmetics/*.gd         ch 13   characters and hats
  game/table_room.gd, card_3d.gd, card.gdshader   ch 12 (from the original course)
  sfx.gd                 ch 12   synthesized sounds
tests/test_rules.gd, test_run.gd, calibrate_run.gd   ch 04, 14
```

**Not needed for singleplayer:** `scripts/net/net.gd`, `scripts/dev/bot.gd`, and the server `.bat` files.

---

## How to work through it

1. Every chapter starts with **why** and ends with **"Check it works"**.
2. Code blocks are real excerpts from this repo. The file and approximate line numbers are given so you can read the whole function.
3. Run the game from the Godot editor (F5), or from a terminal:

   ```powershell
   $g = "C:\path\to\Godot_v4.x_console.exe"
   & $g --path .                                                       # play
   & $g --headless --path . --script res://tests/test_run.gd           # tests
   ```

## Glossary

| Word | Meaning |
|---|---|
| **seat** | A player index at the table. **0 is always you.** |
| **game** | One round of Cambio, which ends with scores. |
| **phase** | qualifier, tourney or boss. Each phase is several games. |
| **stage** | One cycle of the 3 phases plus a market. |
| **run** | Everything from "New run" to victory or game over. |
| **mods** | Per-seat rule numbers (`turn_limit`, `peeks`, ...). Charm, cheat and stage effects are resolved into them by the `EffectStack`. |
| **charm** | A passive shop purchase that takes a slot. |
| **item** | A consumable you use during a game. It takes a slot until used. |
| **spell** | An enchantment on one card in your deck. |
| **cheat** | A boss ability. Each boss has 1 cheat, plus more on later stages. |
| **view** | The dictionary of everything **you** are allowed to see right now. |
| **autoload** | A node Godot creates at startup that every script can reach by name. Like a module-level singleton. |
