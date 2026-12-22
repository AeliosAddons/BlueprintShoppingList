# Changelog

Version numbers: the last number goes up for fixes, the middle number for new features.
Bump `## Version:` in `BlueprintShoppingList.toc` to match the newest entry here.

## 1.19.13
- The Auction House list rows now have edging on the left and right sides too, so each row is fully framed.

## 1.19.12
- Restyled the Auction House list rows:
  - Flat dark bars with thin gold-brown edges replace the tapered house-chest art, so the rows line up cleanly.
  - Decor pictures sit on a dark square, so they fill their frame.
  - The window is a little wider, so longer names fit.

## 1.19.11
- The Auction House list now uses each decor item's square bag icon, the same kind dyes use, instead of the catalog's cut-out picture. That picture didn't fill its frame and overlapped the border.

## 1.19.10
- Tidied up the Auction House list:
  - Item icons sit in a proper frame, with a quality-colored border.
  - Prices are rounded to whole gold, in a fixed column clear of the row's edge. Hover an item for the exact price each and in total.
  - Items with no price yet show a small magnifier instead of the word "search".
  - Rows are a little taller, and the total at the top is in whole gold.

## 1.19.9
- The Learn decor button now works on any housing decor in your bags, not just pieces on your blueprint. To go back to blueprint pieces only, untick "Learn decor works on all decor" in the options.
- It also appears when you close any vendor while you have decor in your bags, so decor bought outside the blueprint gets learned too. `/bsl learn` works even with no blueprint loaded.

## 1.19.8
- The Learn decor key now shows in bigger, outlined gold text on the button's icon, so it's easy to spot.
- The Auction House list is wider, so long names like "Literature of the Green Dragonflight" fit without being cut off.
- CurseForge and GitHub release notes now show only the newest version's changes, not the whole changelog.

## 1.19.7
- The saved blueprints menu now shows the name of the list you're looking at ("All saved blueprints", or "Not saved"). Before, it could show "Include in "All saved blueprints"", picked up from a checkbox inside the Manage menu.

## 1.19.6
- New addon icon in the AddOns list: a house drawn on blueprint paper, with a gold checkmark. It's in `Media/Icon.tga` (64×64 for the game) and `Media/Icon.png` (256×256 for project pages). `Media/make_icon.py` regenerates both.

## 1.19.5
- The Learn decor button has a key, **F** by default. Press it to learn the next piece.
  - The key only belongs to the button while the button is on screen, so F does its usual job the rest of the time.
  - The key is shown on the button's icon.
- Change it under "Learn decor key" in the options (a list of common keys, or None), or type `/bsl learnkey <key>` for any key, such as `/bsl learnkey CTRL-F`.

## 1.19.4
- The "Cost of what's missing" summary now fits:
  - Currencies show as an amount and an icon, without the name. Gold is rounded to whole gold.
  - If it still doesn't fit, the end becomes "+N more".
  - Hover the cost for the full breakdown: every currency by name, how much you have and how much you're short.
- Item costs (when a vendor wants items instead of currency) now show in the summary as well.

## 1.19.3
- Much less chat spam. Teleports and loading screens no longer repeat "Item (x / y)" for everything on your list:
  - During a loading screen the game briefly reports your house chest as empty. That's now ignored instead of being treated as losing everything, then regaining it.
  - No progress messages for 10 seconds after a loading screen.
  - A piece is only announced when you reach a new count of it, so counts that dip and come back stay quiet.
- To turn progress messages off completely, untick "Chat message when an item is ticked off" in the addon's options.

## 1.19.2
- More endeavor vendors are recognized. When their endeavor isn't the one running in your neighborhood, their decor goes under Temporarily Unavailable:
  - Hesta Forlath (Artistic Aid);
  - Pascal-K1N6 (Moderate Mechanization);
  - Throska (Knock-off Amani).
- Endeavor vendor names now match however they're written, with or without hyphens and in any capitalization ("Pascal-K1n6" or "Pascal K1N6").
- Decor paid for with Community Coupons is recognized as endeavor decor again. This broke in 1.17.2, when currency prices started being read as real costs.

## 1.19.1
- "Buy blueprint list" now handles every kind of price: gold, currencies (Resonance Crystals, Anima, Garrison Resources and so on) and item costs.
  - The confirmation lists the total for each one and shows in red what you're short of. The button's tooltip gives each item's full price.
  - Before, it only counted gold and stopped the whole run the moment you ran out of it.
- When you can't afford something, the run skips it and carries on with the rest. At the end, chat says how many items were skipped and which currency ran short.

## 1.19.0
- **Saved blueprints.** Load a blueprint and choose "Save this blueprint..." from the new menu at the top right (or type `/bsl save <name>`) to keep it under a name. Pick any saved blueprint from the same menu to switch to its shopping list. The addon reopens the last list you looked at.
- **All saved blueprints, combined.** With two or more saved, choose "All saved blueprints" (or type `/bsl all`) for one shopping list covering every house:
  - Decor and dye amounts add up across blueprints: one blueprint using 3 lamps and another using 4 means 7 needed.
  - Rooms and house styles count once.
  - An item's tooltip shows which blueprints use it, and how many each.
- "Manage saved blueprints" in the menu lets you rename or remove a blueprint, copy its code, or leave it out of the combined list.
- The mini tracker, Auction House list, vendor Buy button and Learn decor button all work from whichever list you have open, including the combined one.

## 1.18.2
- The minimized window now matches your zone by name. Your expansion is only used to choose when two zones share a name, like Shadowmoon Valley. Before, it also had to agree on the expansion, and it said "Nothing to buy in this zone" whenever it couldn't work out where you were.
- Zones that Blizzard files straight under Azeroth, such as Mechagon Island and Nazjatar, now get the right expansion. They previously got none, which caused the problem above on Mechagon Island.

## 1.18.1
- A vendor's expansion now goes by where the vendor stands, not by Blizzard's expansion tag on the decor they sell. Firetender Zab'ni put The Coiled Isle under Battle for Azeroth, because his items are tagged that way, as well as under Midnight. The tags are now used only when the zone name can't settle it (two zones are called Shadowmoon Valley, for example).
- The Coiled Isle is listed as a Midnight zone.

## 1.18.0
- New `Overrides.lua`: manual fixes for decor that Blizzard's data puts at the wrong vendor. A vendor you've actually opened still takes priority, and prices still come from the catalog.
  - The 19 Revendreth plants listed under "Decor Z. Tauren" in Hillsbrad Foothills now point to **Mumples**, near the Halls of Atonement in Revendreth (73.1, 52.6). One of them is the Pale Nathrian Rose.
  - Overgrown Valuun Shrub now points to Botanist Taania in Shadowmoon Valley (Alliance) or Botanist Gril'ka in Nagrand (Horde).

## 1.17.2
- Currency prices from the decor catalog (Resonance Crystals and the like) now count toward "Cost of what's missing" and the "Short" warnings. Before, they were only shown on the item's row, and only gold or prices from vendors you'd opened were added up.

## 1.17.1
- Undermine is now its own zone instead of being grouped under The Ringing Deeps, where Blizzard's map tree files it. Siren Isle, K'aresh, Korthia, Zereth Mortis, Mechagon Island and Nazjatar are kept separate too.

## 1.17.0
- New **Learn decor** button. After "Buy blueprint list" finishes and the vendor closes, it appears with a count of the blueprint decor in your bags. Each click uses the next item, adding it to your house chest.
  - Blizzard requires a separate click or key press for each item, so it can't learn them all at once.
  - It's hidden while a vendor is open, because using a bag item there sells it.
  - It also has a keybind and `/bsl learn`. Shift-drag to move it. An option turns it off.

## 1.16.3
- "Buy blueprint list" closes the vendor window when it has bought everything. You can turn this off in the options.
- The "Buy blueprint list" button now sits next to the Merchant and Buyback tabs, sized to fit its text.

## 1.16.2
- Fixed map pins for vendors who stand in both neighborhoods under the same name (e.g. Argan Hammerfist). Blizzard's tracking could point at the Razorwind Shores copy while the vendor on your list was in Founder's Point.
  - Pins from tracking are only used when they're in the vendor's own zone.
  - Otherwise the map opens on the right zone and chat says to open the vendor once there for an exact pin.
- Saved vendor spots are now stored per vendor and zone. The same NPC in two places no longer shares one spot.

## 1.16.1
- Back to the plain map icon (from 1.14.2) on vendor bars. The gold pin still showed a plus sign.

## 1.16.0
- New Auction House list: when you open the Auction House, a small window beside it shows only the missing decor you can buy there: crafted (profession) decor and dyes, plus anything with an Auction House price. Decor is listed first, then dyes, with the cost of each and an estimated total.
- Click an item in it to search the Auction House for that exact name. Shift-click links it in chat.
- The lowest prices from your Auction House searches are remembered and used in the shopping list too, so you get prices without Auctionator or TSM.
- Can be turned off in the options. `/bsl ah` opens it by hand.

## 1.15.0
- Dyes have their own section in the shopping list: anything the blueprint lists as a dye, or anything named "... Housing Dye". They no longer show under "Source unknown" or under a vendor. Prices come from Auctionator or TSM, or from a vendor once you've opened one that sells them.

## 1.14.3
- The map icon on vendor bars is the gold map pin again, now in its "tracked" form, without the plus sign.

## 1.14.2
- The map icon on vendor bars is now a plain map icon with a thin border. The pin artwork didn't stay readable at that size.
- The invisible targeting button now always sits on top of the window, so the window's own layering can't cover it.
- After clicking a vendor bar, chat tells you if the vendor couldn't be targeted, or if the click never reached the targeting button.
- `/bsl debug` prints the macro that ran and what ended up targeted.

## 1.14.1
- Fixed Lua errors after 1.14.0 ("attempt to index field 'db'", e.g. when opening a vendor). The new options code ran before the saved data was loaded, so the addon never finished setting up.
- Added `tests/load_test.lua`, which loads the addon in TOC order like the game does, to catch this kind of problem.

## 1.14.0
- New map icon on each vendor bar, a cleaner pin with a divider, as its own button: click it to put the map pin on the vendor and open the world map there. Clicking the rest of the bar still targets, marks and pings.
- New options panel (Options > AddOns > Blueprint Shopping List, the gear button in the window, Shift-click the minimap button, or `/bsl settings`):
  - Default neighborhood (Automatic by faction, Founder's Point or Razorwind Shores). When decor is sold in both, the list suggests your neighborhood's vendor, and the tooltip lists the other one under "Also sold by".
  - Raid marker for targeted vendors (any of the eight, or none).
  - Ping targeted vendors on or off.
  - Map pin when clicking a vendor bar on or off.
  - Choose a vendor for the keybind automatically on or off.
  - Count decor in your bags as owned on or off.
  - Auction House prices on or off.
  - Chat message when an item is ticked off on or off.
  - Show the minimap button on or off.

## 1.13.1
- Expansions no longer depend on zone names, which can be shared (Shadowmoon Valley is in both Outland and Draenor). In order, the addon uses:
  1. the vendor's exact map, recorded when you open them;
  2. Blizzard's own expansion tag on the decor (the catalog's Expansion filter), using the most common tag among a vendor's items;
  3. the zone name, only when no other zone has that name.
- Same-named zones in different expansions are kept as separate groups.
- "You are here", the mini tracker's zone list and the automatic vendor choice check the expansion as well as the zone name.

## 1.13.0
- The shopping list is grouped by expansion, then zone, then vendor. The expansion you're in comes first, then newest to oldest, with Player Housing neighborhoods at the top.
- Click an expansion header to fold or unfold it. Your choice is remembered.
- Expansions come from each zone's continent in the game's map tree, plus a list of zones on the old continents that belong to later expansions (Midnight's Quel'Thalas, Cataclysm's zones and so on).
- `/bsl print` uses the same grouping.

## 1.12.0
- Clicking a vendor bar now targets that vendor, puts the blue square raid marker on them, pings them and places the map pin, in both the full window and the mini tracker. Right-click a bar for the pin only.
- Removed the separate Target button. The keybind (Key Bindings > AddOns) still targets, marks and pings the chosen vendor.
- `/bsl mark` and `/bsl ping` turn the marker and the ping on or off.

## 1.11.0
- Vendors are grouped by their top-level zone, e.g. Lunelle under Ardenweald, with "Heart of the Forest" shown on her bar.
- Big cities keep their own group (Dornogal, Valdrakken, Oribos and others), using the game's city map flag plus a backup list.

## 1.10.0
- Map pins check that Blizzard's tracking points at the right vendor. If it only knows another seller, chat says so.
- Old map locations that might be wrong are no longer reused. Only spots recorded when you open a vendor are.
- Pins inside buildings or caves are moved onto the zone map.
- A vendor to target is always chosen: one in your zone, a vendor whose nameplate comes into view, one you target, or the first on the list.

## 1.9.1
- Tabs are wide enough for their labels and counts.
- The summary panel uses two fixed columns, so the progress text and the cost and wallet lines can't overlap.

## 1.9.0
- Minimap button with the Icy Cabin Burrow icon: click to open or close, right-click to switch between full and mini, drag to move. Also listed in the addon compartment menu by the minimap. `/bsl minimap` hides or shows it.
- The minimize button now uses Blizzard's own minimize/maximize template.

## 1.8.0
- Redesigned with Blizzard's housing art: the blueprint-window container and header, Housing Dashboard wood signs for zones, list headers for vendors, house chest list rows, housing fill bars, and Blizzard's tab system.

## 1.7.0
- Ignore items: hover a row and click the X. Ignored items leave the list, the totals, the mini tracker and the vendor Buy button. New "Ignored" tab, and `/bsl unignore`.

## 1.6.1
- More reliable targeting for long or decorated vendor names. Titles and notes are removed from names, and a matching nameplate is tried.

## 1.6.0
- Live updates: counts change as soon as decor reaches your house chest or bags, with a short chat message, and a quiet re-check with the server follows.
- Decor and dyes in your bags count as owned, shown as Owned (In Bag) / Total.

## 1.5.0
- Minimize to a small tracker that shows only what you can buy in your current zone. The expand button brings the full window back where it was. Both windows remember their positions.

## 1.4.0
- New layout: Shopping list, Requirements and Already have tabs, plus a summary panel with a progress bar and the cost compared with what you can afford.

## 1.3.0
- "Temporarily Unavailable" section for endeavor decor whose endeavor isn't active in your neighborhood, and for holiday decor whose event isn't running today.

## 1.2.0
- The shopping list is grouped by zone, then by vendor.

## 1.1.0
- Map pins on vendors, using Blizzard's map waypoint.
- Targeting vendors through a secure button and keybind.

## 1.0.0
- Load a Housing Blueprint code and see owned versus missing pieces, total cost, where to buy each piece, and requirements.
- Vendor prices and requirements are learned when you open a vendor. Optional Auction House prices come from Auctionator or TSM.
- A "Buy blueprint list" button on vendors.
