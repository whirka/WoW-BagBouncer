# Bag Bouncer

## v0.1.2-beta

- New option: open clams and other containers for you, a moment after you loot and when you open your bags. Locked boxes are never opened, and nothing is opened in combat, with full bags, or while a vendor, the bank, the mailbox, a trade or the auction house is open. Off by default.

## v0.1.1-beta

- Fixed: moving items to the bank didn't do anything on some setups.
- New toast for each item moved to the bank, with an arrow and a bank icon. Turn it off under Toasts in the options.
- Bank toasts and the "Moved N items" message only count items that really moved. If the bank is full, chat says how many stayed in your bags.

## v0.1.0-beta1

First beta. Bag Bouncer starts in dry run: nothing happens until you turn it off.

- Auto looting with rules: leave trash on the corpse, and when your bags are full, give up the cheapest trash in your bags to make room for something you keep or for better trash.
- Never-destroy and always-destroy lists. Add items by dragging them in, shift-clicking them, or with `/bb keep` and `/bb junk`.
- Safeguards: soulbound and account-bound items, items of Common quality and better, and crafting materials, quest items, recipes, pets and other types you pick, are never destroyed. Destroying asks first unless you turn that off, and always asks for quest items and good-quality items.
- Dry run: see what would be left behind or handed to you to destroy, without anything happening. It's on when you first install, and you're reminded at login while it's on.
- Loosening a safeguard (quality, bound items, protected types, confirmation, old quest items) asks "Are you sure?" first.
- Bag Bouncer never destroys anything itself: it puts the item on your cursor, and you click the ground and say yes to the game's question. Never in combat.
- Safety cap: after 10 items are handed to you for destroying without asking in one minute, the rest of that minute asks first.
- Skinning mode (needs the Skinning profession and a skinning knife in your bags): when your bags are nearly full and the corpse can be skinned, trash is looted and handed to you to destroy, so the corpse empties. Other corpses are looted as usual.
- Optional, with Questie installed: get quest items handed to you to destroy once every quest that uses them is completed. Items that start a quest are never offered.
- Loot toasts for items looted, exchanged, destroyed and moved to the bank: above or below your character, at the lower right, or at the top of the screen.
- Moves chosen items to the bank when you open it, stopping the moment the bank closes. Items on the send-to-bank list are never offered for destroying.
- Warns when your bags are almost full (you pick how many free slots, 1 to 10), and shows a small icon at the lower right of the screen while they're full.
- Optional: hide the loot window while Bag Bouncer loots (it shows again if something you might want is left).
- Tooltips say what Bag Bouncer will do with an item; `/bb why` explains it.
- `/bb destroyed` lists what was destroyed or exchanged; `/bb log` shows everything Bag Bouncer did.
- `/bb` opens Bag Bouncer's own options window (also under Options > AddOns).
