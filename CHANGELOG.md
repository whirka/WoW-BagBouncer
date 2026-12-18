# Bag Bouncer

## v0.3.0-beta

- New: mark items in your bags to sell. Alt-click an item in your bags and it's sold the next time you visit a vendor (with auto sell on); Alt-click it again to unmark it. With a controller: pick a button under "Controller button to mark items" (Vendor section of the options), then with your bags open select an item and hold that button for half a second. The button is only borrowed while your bags are open, and never in combat; the rest of the time it does what it always does. Marked items show a gold coin. Each character has its own marks, and a mark goes away once the item is sold. Also in the options' item lists ("Sell next visit") and with `/bb mark <item>` / `/bb unmark <item>`.
- Corpse sparkles: an emptied corpse no longer shows a sparkle. Gray now means only loot you wouldn't pick up is left on the corpse.

## v0.2.0-beta

- New option: take money and items from the mailbox when you open it, one at a time, with a toast for each item. It stops when your bags are full or the mailbox closes, and never touches mail with cash on delivery. Hold Shift while opening the mailbox to skip it once. Off by default: turn it on under Mailbox in the options.

- New: auto sell. With it on, talking to a vendor sells your gray items and everything on your new always-sell list, one at a time, stopping as soon as the vendor closes. Gray items on your never-destroy or send-to-bank list, and gray items of a protected type (like quest items), are kept. Off by default: turn it on in the new Vendor section of the options or with `/bb autosell`. Add items to the always-sell list under "Always sell" in the options' item lists, or with `/bb sell <item>` (`/bb unsell <item>` takes one off). Items on it are picked up even when you never pick up trash. Each item sold shows a toast with what it fetched (turn off under Toasts in the options).
- New: bag slot markers (in the game's own bag windows). Items auto sell will sell get a gold coin in the corner (or are grayed out, or both: your choice under Vendor in the options). Quest items for quests you no longer have get a check mark, and their tooltip says so (needs Questie).
- Item tooltips now always say what Bag Bouncer does with the item: looted or left on corpses, never destroyed / trash / handed to you to destroy, sold at vendors, moved to the bank. `/bb why` says the same.

- New: a never-loot list. Items on it are always left on the corpse, even items you'd otherwise keep, and even in skinning mode (so a corpse with one on it can't be skinned). Add items under "Never loot" in the options' item lists, or with `/bb leave <item>` (`/bb unleave <item>` takes one off). It only covers looting: an item from the list that's already in your bags isn't touched.

- Fixed: a clam or other container that didn't open once (for example with full bags) wasn't tried again until you logged in again. Now it's tried again after two minutes, up to three times.
- Fixed: containers could be missed when their details hadn't loaded yet, and weren't opened with your main bags full even when your reagent bag had room for what's inside.
- New: `/bb open` opens a container right away, or says why it can't.
- New: when your main bags are full and your reagent bag has room, crafting reagents in your main bags move to the reagent bag. While looting, this is tried before anything is handed to you to destroy to make room. On by default; turn it off under Bag space in the options.
- Fixed: the reagent bag's free slots no longer count as room in your bags (for the bags-full warning, the full-bags icon and making room while looting). A reagent on a corpse still counts as fitting when your reagent bag has room.
- New: sparkles for corpses you've opened. While you point at a corpse, target it or face it with a gamepad, a colored sparkle shows above your character: purple, blue or green when an item of that quality is still on it (the best one shows), gold when something you'd pick up is still there, gray when nothing's left you'd pick up. The corpse's tooltip says the same and lists what you'd still pick up. Addons can't draw on the corpse itself. Settings under "Corpses you've opened" in the options; `/bb sparkle` shows the colors.
- Skinning mode: corpses that can't be skinned (and fishing) no longer ask to destroy anything, not even to make room. With your bags full, what doesn't fit stays where it is.
- Fixed: saying no to destroying an item to make room asked again about the same item on the next corpse. Now a "No" stops the questions for that loot window, and that item isn't offered again until you log in again or `/reload`.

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
