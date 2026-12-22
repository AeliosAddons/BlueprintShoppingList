# Blueprint Shopping List

Paste a Housing Blueprint code and get a shopping list: what you already have, what's missing, where to buy each piece, what it all costs compared with what you're carrying, and what you still need to unlock.

## Install
Copy the `BlueprintShoppingList` folder into `World of Warcraft\_retail_\Interface\AddOns\` and restart the game (or `/reload`).

## Use
- `/bsl` opens the window. Paste a code (for example `AgTz10G+nYJG1KsjHvQ6odRj`) or a blueprint chat link, then press **Load**.
- `/bsl <code>` loads a code straight away.
- **Alt-click** a blueprint link in chat to load it.
- `/bsl refresh`, `/bsl print` (list to chat), `/bsl forget` (clear saved vendor prices).

### Options
Options > AddOns > Blueprint Shopping List, or the gear button in the window, or Shift-click the minimap button, or `/bsl settings`:
- **Default neighborhood**: Automatic (by faction), Founder's Point or Razorwind Shores. Decor sold in both neighborhoods is listed under your neighborhood's vendor, and the tooltip names the other.
- **Raid marker** placed on targeted vendors (or none), **ping**, **map pin on click**, and **automatic vendor choice** for the keybind.
- **Count bag items as owned**, **Auction House prices**, **chat messages** when items are ticked off, and **minimap button**.

### Auction House list
**Saved blueprints:** use the menu at the top right of the window to save the loaded blueprint under a name, switch between saved ones, or open **All saved blueprints**. That's one combined shopping list in which decor amounts are added up across all your houses. Hover an item to see which blueprints use it. `/bsl save <name>` and `/bsl all` do the same from chat.

After "Buy blueprint list" finishes and the vendor closes, a **Learn decor** button appears. Each click uses the next piece of housing decor in your bags (any decor, not just your blueprint's; you can change that in the options), which adds it to your house chest. It also appears after you close any vendor while you have decor in your bags. Blizzard needs a separate click for each item, so it can't be done all at once; you can also bind a key to it. Shift-drag to move it, or open it any time with `/bsl learn`.

When you open the Auction House, a small window beside it lists only the missing decor you can buy there: crafted decor, dyes, and anything with an Auction House price. Click an item to search for it, or Shift-click to link it. Prices from your searches are remembered and used everywhere in the addon. Turn it off in the options, or open it by hand with `/bsl ah`.

### Minimap button
A round minimap button with the Icy Cabin Burrow icon. Click it to open or close the window, right-click to switch between the full window and the mini tracker, and drag it to move it around the minimap edge. Hovering shows how many pieces are left and the gold total. The addon is also listed in the game's addon compartment menu by the minimap. `/bsl minimap` hides or shows the button.

### What the window shows
- **Summary card** (always visible): how many pieces are left, a progress bar, the total cost of what's missing, and whether you can afford it.
- **Shopping list** tab: missing decor and dyes grouped by expansion (click a header to fold it), then zone, then vendor. Each zone and vendor has its own subtotal, and the zone you're in is listed first. Items that aren't sold by a vendor (crafted, drops, quests, achievements) get their own section. If Auctionator or TSM is installed, they're priced from the Auction House.
- **Requirements** tab: placement budget bars, anything that blocks the import, vendor requirements (reputation, renown, endeavor milestones) with a tick or cross, and rooms, fixtures or house styles you still need to unlock. A red dot on the tab means something isn't met yet.
- **Already have** tab: everything in the blueprint you already own or have unlocked.
- **Ignored** tab: items you've chosen to skip. Hover a row on the shopping list and click the **X** to ignore it, or the arrow on the Ignored tab to bring it back. Ignored items are left out of the totals, the mini tracker, Track missing decor and the vendor Buy button. Ignoring applies to every blueprint you load. `/bsl unignore` clears them all.

### Live updates and bags
The list updates on its own as you get things. You don't need to press Refresh. When decor reaches your house chest, whether bought, looted, crafted or rewarded, the counts change straight away and chat confirms it, e.g. "Large Warrens Candle (2 / 3)". A few seconds later the addon quietly re-checks with the game to stay exact. It waits if Blizzard's own blueprint window is open or you're in combat.

Decor items and dyes in your bags count as owned. Counts read **Owned (In Bag) / Total**, so "2 (1) / 3" means you have 2, one of them still in your bags, out of 3 needed. Use bagged decor to move it into your house chest.

### Minimized tracker
The button next to the close button shrinks the window into a small tracker. It shows only the vendors and missing items in the zone you're in, updates as you travel, and has the Target button at the bottom. The expand button on the tracker brings the full window back where you left it. Each window remembers its own position, and `/bsl` reopens whichever one you used last. `/bsl mini` and `/bsl max` switch between them.

### Temporarily Unavailable
Pieces you can't get right now go into their own section at the bottom, and they're left out of the totals:
- **Endeavor decor** whose endeavor isn't the one active in your neighborhood, or any endeavor decor when no endeavor is chosen. The active endeavor is read from the game. Decor from the active endeavor stays in the main list, with its milestone shown as a requirement if your neighborhood hasn't reached it yet.
- **Holiday decor** whose event isn't on the in-game calendar today. Event status is re-checked every 10 minutes.
Items move back into the main list as soon as they become available. Endeavor vendors are recognised from a built-in list (Timicky, Griftah, Roshai Lightstep, Taifa, Harlowe Marl) and from what the addon learns while each endeavor is active.

### Row actions
- Hover: owned, placed and missing counts, cost, requirements and the catalog's source text.
- Shift-click: link in chat. Ctrl-click: preview the decor.
- Alt-click: track it in the objective tracker for directions. **Track missing decor** does this for up to 15 pieces.
- Right-click: put a map pin on that row's vendor.

### Map pins and targeting
- **Map pins**: click a vendor heading to put Blizzard's map pin on that vendor, with the navigation arrow on. Right-click a heading or an item row for the pin only.
  - Once you've opened a vendor, the pin goes where you stood when you opened them, which is exact.
  - Before that, the addon asks Blizzard's decor tracking where the item is sold. It checks the vendor's name and uses the first match. If tracking only knows a different seller of the same item, the pin goes on that seller and chat tells you so.
  - Pins inside buildings or caves are moved onto the zone map so you can see them.
- **Map icon on a vendor bar**: puts the map pin on the vendor and opens the world map there.
- **Clicking a vendor bar** (in the full window or the mini tracker) targets that vendor, marks them with the blue square raid marker, pings them, and puts the map pin on them. The vendor needs to be close enough to see. Right-click a bar for the map pin only. `/bsl mark` and `/bsl ping` turn the marker or ping on or off.
  - Addons can't target from code, so while your mouse is on a vendor bar an invisible secure button sits over it and runs the macro. During combat, bars only place the map pin.
  - Targeting tries the exact name, then a matching nameplate, then WoW's partial-name match. Friendly NPC nameplates (Options > Nameplates) make the nameplate step work.
- **Keybind** (Key Bindings > AddOns > Blueprint Shopping List): target, mark and ping the chosen vendor without the mouse. A vendor in your zone is chosen automatically, as is one whose nameplate comes into view or that you target. Clicking a vendor bar chooses that vendor.

### Vendors
Open a decor vendor once and the addon saves exactly what it charges (gold, currencies, items) and whether you meet its requirements. Until then, prices come from the catalog's source text and are marked "price not confirmed". With a list loaded, a **Buy blueprint list (N)** button appears under the merchant window. It asks for confirmation, buys only what you're missing and skips anything you can't buy yet.

## Notes
- Data saves account-wide (`BlueprintShoppingListDB`), so vendor prices you learn on one character help on all of them.
- Reading catalog source text works best on an English client. Prices learned from vendors work in any language.
- Budget can only be checked while you're in or at your house.
- Turn off the merchant's class filter if a vendor seems to sell nothing from your list.

## Development
The repo root is the addon folder, so WoW can load it straight from your clone. Remove any copied `BlueprintShoppingList` folder from AddOns first, then link the clone in once, from an admin Command Prompt:

```
mklink /J "C:\Program Files (x86)\World of Warcraft\_retail_\Interface\AddOns\BlueprintShoppingList" "C:\Users\<you>\Documents\GitHub\BlueprintShoppingList"
```

After that, edits show up in game with `/reload`.

### Releasing
1. Add an entry to `CHANGELOG.md`, and set the same number in `## Version:` in `BlueprintShoppingList.toc`.
2. Commit, then tag and push: `git tag v1.12.0` then `git push origin main --tags`.
3. GitHub Actions (`.github/workflows/release.yml`, using the BigWigs packager) builds `BlueprintShoppingList-v1.12.0.zip` and attaches it to a GitHub Release.
