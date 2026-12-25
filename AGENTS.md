# Working on Chapter 11 Shopkeeper

Read [README.md](README.md) first for how the game is played and tested. If you are testing as a first-time player, stop there and play.

## How the code is arranged

| Path | What it holds |
| --- | --- |
| `main.gd` | Runs the week and connects the models to the screen |
| `scripts/*Model.gd` | One system each: demand, stock, debt, the court's confidence and so on |
| `scripts/chapters/` | What each hearing asks for |
| `data/dialogue/` | What the characters say, including the finale |
| `tests/` | Headless tests |
| `docs/` | The web version, built by the owner |

## Rules

- `scripts/RandomEventsModel.gd` is the only source of chance.
- The player can always see every requirement of the court. Add no hidden tests.
- Never widen a balance gate to make it pass.
- The dialogue files give away the ending. Leave them alone if you are testing as a player.
- The license is changed by the owner.
- Some comments cite design documents (ROADMAP, DESIGN and others) that aren't in this repository. Ask in an issue if you need what one says.
- Leave `docs/` out of pull requests. The owner rebuilds it after merging.
- Add no analytics, accounts or network calls.
- Use only characters that the default font or `fonts/` can draw. A browser has no other fonts to borrow from, so anything else shows as an empty box.

## Before you submit

Run the tests listed in the README and report the results. If you changed a screen, open it in Godot and look at it.
