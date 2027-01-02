# Chapter 11 Shopkeeper

Run a shop you inherited in the middle of its bankruptcy. You have a loan officer who wants you to succeed, a judge who reads the numbers, and a hearing at the end of each of four chapters.

**Play it:** https://financeprofessormckee.github.io/Chapter-11-Shopkeeper/

A full game is about 42 weeks and takes several sittings. It runs in a browser on a computer. The screens are too wide for a phone. The first visit downloads about 10 MB.

This is a **beta**. The campaign is complete, but it needs players. [Tell me what you think](https://github.com/financeprofessormckee/Chapter-11-Shopkeeper/issues), above all where you were bored, confused or stuck.

## How to play

1. Spend the morning, afternoon and evening of each working day on the shop, a supplier, court paperwork or a visit. **Finish Morning** and the buttons that follow it move time along.
2. On Friday, choose **Close the Books** to see the week's sales and cash.
3. At the Planning Desk, set next week's price, stock order, marketing, maintenance and debt payment. Stock you order now sells next week.
4. Open the **Chapter** tab to see what the court will ask for at the next hearing.
5. From about week 16, people bring you offers. The **Offers** tab shows what each answer would do. You can turn any of them down.

## Your save

Choose **Save** at the start of a week, before your first action. There is one save, and saving again replaces it. Your browser holds the save, so clearing its site data erases it. It keeps a log of your progress there too, which is never sent anywhere.

## Known problems

- The offers that begin around week 16 have been balanced with simulated players only. Tell me if one answer always looks right to you.
- Cash can be hard to follow from one screen to the next.
- There are no pictures or sound.

## Privacy

The game has no accounts, ads or analytics, and it sends nothing from your browser. GitHub hosts the page and receives the usual visitor information, such as your IP address.

## How it was made

The code was written with AI coding agents in [Godot](https://godotengine.org) 4.6. A few symbols come from a subset of [DejaVu Sans](fonts/LICENSE-DejaVu.txt).

## Run it from the source

1. Install [Godot 4.6.2](https://godotengine.org/download/archive/4.6.2-stable/), the standard version.
2. Download or clone this repository.
3. Open `project.godot` in Godot and press F5.

The web version in `docs/` needs a web server and won't run if you open `index.html` from a folder.

## Tests

After the first import (`godot --headless --path . --editor --import`), run:

```
GODOT=/path/to/godot bash tests/run_parallel.sh
GODOT=/path/to/godot bash tests/balance/run_balance.sh
GODOT=/path/to/godot bash tests/balance/run_offers.sh
```

Expect 0 failed in every group and all 27 suites run, then `BALANCE GATE: PASS` and `OFFERS GATE: PASS`.

## Contributing

Bug reports and playthrough notes are welcome as issues. Please open an issue before changing rules, balance or the save format. [AGENTS.md](AGENTS.md) explains how the code is arranged and what must stay true.

## Permissions

The game is free to play. See [LICENSE.md](LICENSE.md) for what you can share and what needs permission, and [THIRD_PARTY.md](THIRD_PARTY.md) for the software it includes.
