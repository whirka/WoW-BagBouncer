# Bag Bouncer

A WoW addon: auto looting with rules. It leaves the trash the player chooses, hands them items to destroy (the player confirms in the game's prompt), never touches what they protect, and shows loot toasts. Author name: Whirka. The name was chosen by the user. The repo folder is still `LootManager`, but the addon (TOC, game folder, zip) is `BagBouncer`. Renaming again after a release would lose players' settings; a rename touches the TOC file name and title, the folder, `BagBouncerDB`, `BagBouncerCharDB`, the `BagBouncer*` frame names, `/bb`, the scripts' `$name`, `.pkgmeta` and the docs.

- **Client:** "WoW Forever", interface `16001`, Lua 5.1. Its API is mostly retail's, but not all; check before assuming a retail function exists. Code here calls the `C_*` version when it exists and falls back to the old global (see `Core.lua`'s item and bag helpers). Keep doing that.
- **Safety first:** the addon destroys items. Every new destroy path goes through `ns.RequestDestroy` (Destroy.lua), which re-checks the slot, refuses when the cursor holds something, confirms when it must, and honours dry run. Addons can't call `DeleteCursorItem` here, so a destroy is a hand-off: the item goes on the cursor and the player destroys it through the game's own prompt. Never call `DeleteCursorItem`.

## Files

| File | What |
| --- | --- |
| `BagBouncer.toc` | Load order: Defaults, Rules, Core, Dialog, Toasts, BagStatus, Destroy, Loot, Sparkles, Bank, Vendor, Mail, BagMarks, Open, Options. |
| `Defaults.lua` | Default settings. `ns.LIST_KEYS` are item lists, filled only when missing (never merged). |
| `Rules.lua` | Pure logic with **no game API**, unit-tested: the verdict for an item (keep / trash / destroy), what to do with a corpse's item, exchanges, old quest items, loot chat parsing, defaults. Put new testable logic here. |
| `Core.lua` | Saved settings, `ns.Print` / `ns.Log`, item / bag / quest helpers, the lists, tooltips, `/bb`. Other files run setup through `ns.OnLoad(fn)`. |
| `Dialog.lua` | Bag Bouncer's own confirmation dialog (`ns.Confirm`, `ns.ConfirmYesNo`), one at a time, queued. |
| `Toasts.lua` | The toast stack, looted-item toasts from `CHAT_MSG_LOOT`, `/bb toast`. |
| `Destroy.lua` | The destroy queue, the confirmation dialog, the bag scan for always-destroy and old quest items. |
| `Loot.lua` | Auto looting: the `autoLootDefault` CVar, the fast path, the one-at-a-time path for exchanges and skinning mode. |
| `BagStatus.lua` | The almost-full warning (`Rules.BagWarning`, only on crossing the threshold) and the full-bags icon at the lower right. Reagent bag (`Enum.BagIndex.ReagentBag`; "Forever" has one): with the main bags full, `ns.MoveOneReagent` moves crafting reagents (`GetItemInfo`'s 17th return) from general bags to it by pickup / put down (never right-click); Loot.lua tries it before any make-room destroy. `ns.FreeSlots` counts only general bags (`ns.IsGeneralBag`: not profession bags, not the reagent bag). |
| `Sparkles.lua` | Corpses you've opened: when a loot window closes, each source corpse (`GetLootSourceInfo`, else the dead target / soft target) gets `Rules.CorpseMark` of what's left (best quality from Uncommon up; else gold if `Rules.WouldLoot`; else gray if anything is left; an emptied corpse is forgotten, so no sparkle or tooltip line). Shown as a sparkle at a fixed spot (addons can't draw on a corpse; no raid markers: the user doesn't want them) while the corpse is mouseover / softinteract / target, and as a unit-tooltip line. Loot.lua feeds it through `ns.LootSlots` and `ns.NoteLootState`. Remembered for the session only. |
| `Mail.lua` | Mailbox looting (`db.autoMail`, off by default): once per visit, at the first `MAIL_INBOX_UPDATE` after `MAIL_SHOW`, takes money (`TakeInboxMoney`) and attachments (`TakeInboxItem`) one per 0.45 s, scanning from the last mail (taking can delete a mail). Never cash-on-delivery mail; Shift held skips the visit; stops when the bags are full, the mailbox closes, or on `ADDON_ACTION_BLOCKED`; something that won't come out after 3 tries is skipped. Item toasts ("from the mailbox"). Dry run only says. |
| `BagMarks.lua` | Markers on the game's own bag slots (`Rules.BagMarks`; `db.bagMarks`): gold coin and/or gray veil for what auto sell will sell, a check mark for old quest items. Each marker is Bag Bouncer's own child frame, kept in a weak table (no fields on the game's buttons); buttons found through `ContainerFrameN` / `ContainerFrameCombinedBags` (`EnumerateValidItems`, else `<frame>ItemN`). Refreshes (coalesced, `ns.RefreshBagMarks`) on bag / item / quest events, the frames' `OnShow` / `UpdateItems`, list and option changes. Bag addons (Baganator, Bagnon) aren't marked. Also hooks each button's `OnClick` (HookScript, once): Alt + left click toggles the item on this character's sell-next-visit list (`ns.ToggleSellMark`). `/bb mark` with no item (`ns.MarkHovered`, for a controller macro) toggles the bag item under the mouse (`GetMouseFoci` / `GetMouseFocus`, one of the hooked bag buttons), else the bag item in `GameTooltip` (a controller's selection). Controllers: `db.markButton` (a pad key from `Rules.MARK_BUTTONS`, default off) is bound to the hidden `BagBouncerMarkButton` by a priority `SetOverrideBindingClick` only while a bag frame is shown (their `OnShow` / `OnHide`, `ns.UpdateMarkButton`), cleared at `PLAYER_REGEN_DISABLED`, never set in combat; held 0.5 s (`AnyDown` / `AnyUp`) it calls `ns.MarkHovered`. |
| `Bank.lua` | Moves chosen items to the bank when it opens (`Rules.ShouldBank`). |
| `Vendor.lua` | Auto sell (`db.autoSell`, off by default): at `MERCHANT_SHOW` (or the interaction event with the merchant type) sells what `Rules.SellReason` names (items marked to sell, `item.markedToSell` from `ns.ItemInfo`; the always-sell list `vendor`; grays unless never-destroy / send-to-bank / protected type; only items with a vendor price) by `UseContainerItem`, one at a time, checking each left its slot; a marked item's mark goes once none of it is left in the bags; stops when the vendor closes, the cursor holds something, a destroy is pending, or on `ADDON_ACTION_BLOCKED`. Dry run only says. |
| `Open.lua` | Opens containers (clams; `Rules.ShouldOpen`) after a loot window closes and when the bags open (hooks `ToggleAllBags` & co. at `PLAYER_LOGIN`). One at a time; never in combat, while casting or looting, with full bags, or with a vendor / bank / mail / trade / auction window open (right-click would sell or move the item). On `ADDON_ACTION_BLOCKED` it sets `db.openNeedsClick` and then only opens one per bag-open (a key press). An item that gives no loot window is retried after 120 s, at most 3 times a session; "not a container" is only cached once the item's data has loaded. Full main bags don't block it when the reagent bag has room. `/bb open` opens one now (a typed command counts as a key press) or says why not. |
| `Options.lua` | Options > AddOns > Bag Bouncer. |
| `spec/` | busted tests. `load_spec.lua` loads every TOC file against stand-ins for the game. |

Saved data is account-wide, in `BagBouncerDB`: the settings, the lists (`whitelist` = never destroy, `blacklist` = always destroy, `bank.items`, `neverLoot` = always left on the corpse, `vendor` = always sell), and `log`. Per character, in `BagBouncerCharDB` (`ns.charDB`, defaults `ns.CHAR_DEFAULTS`): `sellNext` = sell at the next vendor (the "mark to sell" list; `ListTable("sellNext")`). Item tooltips and `/bb why` always show `Rules.ItemFate` (loot / destroy / sell / bank, one line); keep it in step with new rules.

## Commands

```powershell
.\scripts\check.ps1   # luacheck, must report 0 warnings
.\scripts\test.ps1    # busted under Lua 5.1, through WSL
.\scripts\build.ps1 -InstallTo "<game folder>\Interface\AddOns"   # build and install into the game
.\scripts\make-icon.ps1   # redraw media\icon-400.png
```

Machine-specific paths (the game folder, the account folder) are in `CLAUDE.local.md`, which isn't committed. Keep personal details out of committed files.

- **Edit this repo, never the installed copy** in the game folder. Install with `build.ps1 -InstallTo`.
- **Reloading:** `/reload` picks up changed files. Adding a file or changing the TOC needs a full game restart; tell the user which one applies.
- **New game functions:** add each one the addon starts using to `read_globals` in `.luacheckrc`.
- **Planning notes** are in `docs/Planning/`, which is git-ignored. Never commit them.
- **Releasing:** see [RELEASING.md](RELEASING.md). Only tag or push when the user asks.

## How it works

- **Verdicts** (`Rules.Classify`): never-destroy list → keep; send-to-bank list → keep; always-destroy list → destroy (even protected qualities, but those always ask); old quest item with the option on → destroy; soulbound / account-bound (`protectBound`, on by default; bags' `isBound` or a bind-on-acquire `bindType`) → keep; unknown quality → keep; protected quality → keep; protected type → keep; else trash.
- **Looting:** while the addon is on, the game's `autoLootDefault` CVar is kept at 0 and `db.autoLoot` holds the player's choice; at `PLAYER_LOGOUT` the CVar is set back to that choice. If anything turns the CVar on while the addon runs (`CVAR_UPDATE`, name `autoLootDefault` or older `AUTO_LOOT_DEFAULT_TEXT`), that's taken as "auto loot on": `db.autoLoot = true` and the CVar goes back to 0 on the next frame (not inside the game's settings code). With `db.autoLoot` off, the addon doesn't touch the loot window unless the auto-loot key is held; the options dim the looting options and say so. The never-loot list (`Rules.NeverLoot`, `ctx.neverLoot`) is outside the verdict: `Rules.LootAction` leaves those items before anything else, even kept ones and in skinning mode; it never affects bag items, so it clashes with no list (`ListConflicts` only adds notes). On `LOOT_READY`: with plenty of room every item is looted or left at once; with the bags nearly full, slots are handled one at a time (`HandleSlot`), each waiting for `LOOT_SLOT_CLEARED`, so exchanges and skinning mode can make room. Making room is allowed only per `Rules.MayMakeRoom`: never after the player refused a destroy in that loot window (`session.declined`), and with skinning mode on only for skinnable corpses (no asking on other corpses or fishing). `ns.BagTrash` skips items refused this session (`ns.WasDeclined`). When only deliberately left items remain, the window is closed.
- **Toasts:** looted items come from loot chat messages (so hand looting shows too). `ns.QuietNextLoot(id)` stops a second toast for an item the addon already toasted (exchanges) or is about to destroy (skinning mode).
- **List conflicts:** every list addition goes through `ns.AddToList`, which asks `Rules.ListConflicts`: being on a clashing list (never-destroy vs always-destroy, always-destroy vs send-to-bank) or a protection the always-destroy list will beat (quality, type, bound) shows a Yes/No confirmation; settings the player may want to change (looting off, dry run, bank moving off) are only said in chat. Add new list types or protections there too.
- **Safety rails:** new installs start in dry run (with a login reminder while it's on). Options that loosen a safeguard go through `ConfirmLower` (Options.lua); keep that for any new protection. Destroys that don't ask are capped at `maxAutoDestroysPerMinute` (default 10, no UI) via `Rules.OverLimit`; past the cap they ask instead of stopping, so looting never stalls.
- **Destroying:** one request at a time, as a hand-off (`HandOff` in Destroy.lua): Bag Bouncer's dialog ("Destroy X to make room for Y?" when the request has `forItem`, else "Destroy X?" and the reason; buttons "Pick up X" / "No") when it must ask, else straight to the cursor (never in combat; resumes at `PLAYER_REGEN_ENABLED`). The item waits on the cursor 20 s (60 s once `DELETE_ITEM_CONFIRM` shows the game's question), then goes back. It counts as destroyed only if the bags then hold fewer of it. While the game's question is up the item is off the cursor but locked in its slot: that's still pending (seen 2026-12-03). Unlocked in the bags and off the cursor → put back; put back or timed out → declined for the session. Looting waits on `onDone` meanwhile.

## Not yet verified in the game

Written from retail's API and not yet tested on this client; check these first when testing:
- Whether turning `autoLootDefault` off stops the game's own auto loot, and `LOOT_READY` then fires with the window open.
- `C_Container.GetContainerItemQuestInfo` and `C_QuestLog` on this client (old quest items).
- `UseContainerItem` moving items into the bank, and selling at a vendor (Vendor.lua; `MERCHANT_SHOW` / `MERCHANT_CLOSED` on this client).
- Opening containers from addon code (`UseContainerItem` on a clam) outside a key press: allowed, or ADDON_ACTION_BLOCKED (Open.lua then falls back to one per bag-open). Also whether `hasLoot` / `ITEM_OPENABLE` find clams here.
- Corpse sparkles (Sparkles.lua): whether `GetLootSourceInfo` gives corpse GUIDs here (else only the dead target / soft target is credited), whether `UnitGUID` of a corpse is a secret value (then nothing shows), whether `Interface\Cooldown\star4` and `Texture:SetRotation` exist, and whether the unit tooltip hook fires for corpses (mouseover and gamepad soft target).
- Mailbox looting (Mail.lua): whether `TakeInboxItem` / `TakeInboxMoney` work from addon code here, and whether taking a mail item also sends a loot chat message.
- Bag markers (BagMarks.lua): whether this client's bag frames are `ContainerFrameN` with `EnumerateValidItems` / `GetBagID`, and whether the coin (`Interface\MoneyFrame\UI-GoldIcon`) and check (`Interface\RaidFrame\ReadyCheck-Ready`) textures exist.
- Marking to sell: whether Alt + left click on a bag slot does nothing of its own on this client (the hook runs after the game's click), whether the Gamepad UI's bags are the same `ContainerFrame` buttons, and whether a controller's bag selection shows `GameTooltip` with the item (what `/bb mark` alone relies on), and whether the borrowed pad button works for the shoulders and triggers (R3 does; Square and Triangle don't, the Gamepad UI keeps them while the bags are open; L2 / R2 don't work reliably, they page the crossbar; all 2026-12-18).
- Toast positions "above / below your character" are offsets from the screen centre (the camera usually keeps the character there); addons can't read the character's screen position.

## How the game behaves (learned by testing; don't re-try what failed)

- **Never open the game's Settings window from addon code** (`Settings.OpenToCategory` from `/bb`): it taints the window, and closing it then hits the Gamepad UI's protected `SetPreferredGamepadInteractTarget` (ADDON_ACTION_FORBIDDEN, seen 2026-12-03). `/bb` opens `BagBouncerWindow`, which borrows the options page. Don't write fields onto Blizzard objects (e.g. the settings category) either.
- **Addons can't destroy items on this client.** `DeleteCursorItem` is protected: called from addon code, even inside a button click, it gives ADDON_ACTION_BLOCKED (2026-12-03). `PickupContainerItem` still works (the item reached the cursor).
- **Never use the game's StaticPopup dialogs** (or `StaticPopupDialogs`, or `UISpecialFrames`). With the Gamepad UI on, closing a dialog an addon showed hits `SetPreferredGamepadInteractTarget` (ADDON_ACTION_FORBIDDEN, 2026-12-03), and the same session spammed BuffFrame secret-value errors "tainted by 'BagBouncer'" (TomTom and WaypointUI, which also use StaticPopups, caused the same ones). Every question goes through `ns.Confirm` / `ns.ConfirmYesNo` (Dialog.lua), Bag Bouncer's own frame.
- **No key bindings or modifier keys from a controller.** This client doesn't read addon `Bindings.xml` ("Unrecognized XML: Binding", seen 2026-12-02 in ControllerRadial). With the Gamepad UI on, the game holds every pad button with priority override bindings, and never sends Alt / Shift / Ctrl. Reach controller players through a priority override binding (`SetOverrideBindingClick(owner, true, ...)`, out of combat) or a macro on the crossbar (`/bb ...`) instead.
- **Old quest items need Questie.** This client doesn't report which quest an item starts or belongs to (`GetContainerItemQuestInfo` gave no quest IDs), and guessing from quest-log text flagged items still in use (2026-12-03). `Rules.IsOldQuestItem` now relies on `LibQuestieDB.Item.Get(id, "relatedQuests" / "startQuest")`: old only if every related quest is completed and none is in the log. Quest starters (Questie's `startQuest` or the tooltip's `ITEM_STARTS_QUEST` line) are never old. No Questie: nothing is old.
- **Skinning mode needs the Skinning profession** (`ns.KnowsSkinning`: skill line 393 via `GetProfessions`, else the skill-line list by the name of spell 8613; can't tell → no) **and a knife in the bags** (`Rules.SKINNING_TOOLS`, or an item named like "Skinning Knife"). Without the profession its checkbox is disabled and `/bb skin` refuses.
- **Skinning mode only acts on skinnable corpses** (not yet verified in game; only the `UNIT_SKINNABLE_LEATHER` line, not herb / mining / engineering corpses): each loot slot's source GUID (`GetLootSourceInfo`) is matched against target / mouseover / softinteract / softenemy, whose tooltip is checked for the `UNIT_SKINNABLE_*` lines; creatures seen that way are remembered in `db.skinnableNPCs`. Unknown → not skinnable, so nothing is destroyed. GUIDs and tooltip text may be secret values here: everything goes through `Plain()` / `pcall`.
- **The AddOns list (`AddOns.txt`) and saved variables are only written at `/reload` or logout.** A missing `BagBouncer.lua` doesn't mean the addon didn't load.

## Debugging with the user

- **Saved files:** ask the user to `/reload`, then read the saved file. Nothing reaches disk until a `/reload` or logout.
  - Settings, lists and `log` (chat output plus `ns.Log` lines, including each loot decision): `<game folder>\WTF\Account\<account>\SavedVariables\BagBouncer.lua`
  - Lua errors (BugSack): `<game folder>\WTF\Account\<account>\SavedVariables\!BugGrabber.lua`
  - The real paths are in `CLAUDE.local.md`.
- **`/bb why <item>`** says what the rules make of an item. **Dry run** shows what looting would do without doing it.

## Conventions

- **Files:** UTF-8 without a BOM (the game and luacheck both choke on a BOM). Tabs for indentation in Lua.
- **Windows PowerShell 5.1 quirks:**
  - `Set-Content`/`Out-File` can add a BOM, so write files with `[IO.File]::WriteAllText(path, text, (New-Object Text.UTF8Encoding $false))` or the Write tool.
  - Multi-line `git commit -m` doesn't survive; write the message to a file and use `git commit -F`.
  - Embedded double quotes get mangled when passed to `wsl`; put WSL commands in a script file.
- **Commits:** end commit messages with the `Co-Authored-By` line. Don't push or tag unless asked.
- **Writing for the user:** write user-facing text (chat output, CHANGELOG, CurseForge description, options) for players, in plain language.
