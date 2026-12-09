**Summary (short description):**
Auto looting with rules: leave the trash you choose on the corpse, get rid of junk in a couple of clicks, protect what you care about, and see your loot as toasts.

---

# Bag Bouncer

> ## ⚠️ Addon is in early development. Use at your own risk.
> Bag Bouncer makes it easier to get rid of items, but it never destroys anything by itself: it puts the item on your cursor, and the game asks you to confirm. Saying yes is your decision and your responsibility. It can also leave items on corpses, based on your rules. It starts in **Dry run** mode, where nothing happens and you only see messages saying what would have happened. Once your rules do what you expect, turn dry run off with `/bb dryrun` or the checkbox in the options.

Tired of full bags of gray junk? **Bag Bouncer** loots for you and follows your rules: what to leave on the corpse, what to get rid of when your bags are full, and what must never be touched. When something should go, it hands it to you, ready to drop. It's built around safeguards, and a dry run lets you test your rules before anything happens.

## Features

- **Never-destroy and always-destroy lists.** Drag an item in, shift-click it, or type `/bb keep` or `/bb junk` with the item.
- **Never pick up trash.** Gray items stay on the corpse.
- **Make room.** When your bags are full, the cheapest trash you carry is handed to you for destroying to make room for something you keep (like the leather you just skinned), or for trash worth more.
- **Skinning mode** (for skinners carrying a skinning knife). With one free slot or none, trash on a skinnable corpse is looted and handed to you to destroy, so the corpse empties and can be skinned. Corpses that can't be skinned are left alone.
- **Loot toasts** for items looted, exchanged, destroyed and moved to the bank. Put them above or below your character, at the lower right, or at the top of the screen.
- **Open clams and other containers** (optional) a moment after you loot and when you open your bags. Locked boxes are never opened, and nothing is opened while a vendor, the bank, the mailbox or a trade is open.
- **Hide the loot window** while Bag Bouncer loots for you. It comes back if something you might want is left on the corpse.
- **Bag space warnings.** A heads-up when your bags drop to the number of free slots you choose (1 to 10), and a small icon at the lower right while they're full.
- **Bank helper.** Moves crafting materials, or any items or types you choose, to the bank when you open it, and stops the moment the bank closes. Items on your send-to-bank list are also never offered for destroying.
- **Finished quest items.** With Questie installed, optionally get quest items handed to you to destroy once every quest that uses them is completed. Items that start a quest, and anything Questie doesn't know, are never offered.

## Safeguards

- **Quality threshold:** by default nothing of Common (white) quality or better is ever trash. Pick a higher threshold if you like.
- **Bound items:** soulbound and account-bound items, and items that bind when picked up, are never trash (on by default).
- **Protected types:** crafting materials, quest items, recipes, gems, pets and mounts, bags, keys and glyphs are never trash unless you say so.
- **You always have the last word:** Bag Bouncer never destroys anything. It puts the item on your cursor; you destroy it by clicking the ground and saying yes to the game's own question. To keep it, click an empty bag slot (or just wait: after 20 seconds it goes back by itself).
- **Confirmation:** by default Bag Bouncer asks before picking an item up. You can turn that off for trash, but quest items, bound items and good-quality items always ask. Nothing is picked up during combat.
- **Dry run mode to confirm your rules:** a checkbox that turns every action into a message, so you can see exactly what your rules would do before trusting them.
- **No accidental changes:** loosening any safeguard asks "Are you sure?" first.
- **Safety cap:** if 10 items are handed to you for destroying without asking within a minute, Bag Bouncer asks before each one for the rest of that minute.
- **Checks before every hand-off:** the item must still be where it was, and nothing else can be on your cursor.
- **Tooltips** say what Bag Bouncer will do with an item, and `/bb why` explains why.

## Commands

| Command | What it does |
| --- | --- |
| `/bb` | Opens the options (close them with the X, or `/bb` again) |
| `/bb keep <item>` / `/bb unkeep <item>` | Never-destroy list |
| `/bb junk <item>` / `/bb unjunk <item>` | Always-destroy list |
| `/bb bank <item>` / `/bb unbank <item>` | Send-to-bank list |
| `/bb why <item>` | What would happen to an item, and why |
| `/bb list` | Shows your lists |
| `/bb destroyed [number]` | What was destroyed or exchanged recently (and, in dry run, what would have been) |
| `/bb log [number]` | Everything Bag Bouncer did recently, including each loot decision |
| `/bb dryrun` | Turns dry run on or off |
| `/bb skin` | Turns skinning mode on or off |
| `/bb scan` | Checks your bags for items to destroy now |
| `/bb toast` | Shows test toasts |

## Good to know

- **Bag Bouncer does your auto looting** while it's on, in place of the game's Auto Loot option (its own Auto Loot checkbox replaces it). If you remove the addon, the game's option is as you left it.
- **Lists and settings are shared by all your characters.**
