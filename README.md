# One More Quest

A World of Warcraft addon for **WoW Forever**, made for a small group of friends (a few dads) who level together and want to reach 60 as a party. It works alone, but most features come alive when everybody in the group runs it.

Works with English and German clients. `/omq features` shows the full list in the game.

## A look at it

Design mockups made while building the addon (some still with German texts); the game windows look close to this.

| | |
|---|---|
| ![Forever Journey journal](docs/images/journey_journal.png) | ![Journey cards: face down, seen, unlocked](docs/images/journey_cards.png) |
| **Forever Journey:** the journal with its tabs and cards | **Journey cards:** face down, seen at another dad, unlocked |
| ![Flex](docs/images/journey_flex.png) | ![Unlock cards](docs/images/unlocks.png) |
| **Flex:** a dad shows off a card | **Unlocks:** the cards for each new feature |
| ![Dad Duel reveal](docs/images/duel_reveal.png) | ![Dad Duel pick](docs/images/duel_pick.png) |
| **Dad Duel:** reveal, best value wins the round | **Dad Duel:** pick one of your slain foes in secret |
| ![Spell Rhythm](docs/images/rhythm_play.png) ![Spell Rhythm result](docs/images/rhythm_result.png) | ![Flight Quiz](docs/images/quiz.png) |
| **Spell Rhythm:** play your spells to the beat | **Flight Quiz:** questions about your own journey |
| ![Auction Helper](docs/images/auction.png) | |
| **Auction Helper:** post everything worth more, one click each | |

## Features

### Playing together
- **One more quest?** `/omq` starts a vote: one more quest or bed time. If it is one more quest, the arrow leads the group to the next quest every dad has (its objectives, or the turn-in once all are done), or to a new one everybody can take. Bed time hands out titles for the session.
- **Group statistics** for the session, ranked between the dads: XP per hour, levels, gold, yards walked and on follow, damage share, killing blows, deaths, near deaths, fights started and more, plus lifetime statistics of every character. Shown in one statistics window with tabs, every statistic as a tile with its own icon and the ranking of all dads; the hover over the minimap icon shows a short summary.
- **Level 60 forecast:** time to level 60 at your own pace and against a reference, as played hours and real days (`/omq lvl60`). `/omq played` shows played time without AFK and capital city time.
- **Quest sharing:** quests are shared and accepted automatically between dads up to 5 levels apart; when the whole group is in one zone, the quests of that zone are shared.
- **Group quest tracker** with every dad's progress on shared quests.
- **Meeting point** and map pin shared with the group; arrow to the nearest dad when you fell behind; follow key for the nearest dad; follow the group's flights.
- **Group item level**: a round icon left of the group frames shows how far the average item level of your group is from yours; hover lists every member, right click hides it for this group.
- **My item level**: a round icon below the lower trinket slot of the character window shows your own average item level; hover shows every slot.
- **Gear points**: left click on either icon switches from item level to gear points - the spec points of all worn items as a share of the spec's pre-raid BiS, scaled to the level, so classes and specs can be compared.
- **Item score** in every item tooltip, for you and every dad: what each one wears and whether the item is an upgrade for his class and role.
- **Mana break note** when a dad drinks.

### Runs
All runs live in the run bar above the check bar; one run at a time, with a small arrow, a tracker card and markers on the world map.
- **Quest Run:** pick 1, 3, 5 or 7 quests; OMQ plans the shortest way through quest givers and objectives.
- **Area Run:** pick a zone; OMQ plans one way through all its quests and their follow-ups (up to 4 levels above you), including escort, buy and craft quests. Quests starting outside the zone are named when you are near their giver; the quest card says how many quests turning it in opens.
- **Dungeon Run:** one way through every pre-quest that picks up all dungeon quests of a dungeon, woven chains and special steps (e.g. the Mallet of Zul'Farrak) included.
- **Chain Run:** guided quest chains every dad should do (Cozy Sleeping Bag, Night Watchman's Torch) and the class quest chains of your class and race; in a group the dads see each other's step.
- **Grind Run:** pick a zone or grind right here; the arrow leads you to a spot full of mobs of your level (or the zone's gold spot). After 30 or 60 minutes: XP per hour, level percent, loot worth and gold, and a leaderboard of the dads per spot.
- **Set a goal** (`/omq goal`, the flag icon in the check bar): give yourself a goal with a time limit - farm an amount of gold, reach the next level or kill a dungeon's end boss - with a card that shows progress, time left and your pace, and a result card at the end; `/omq goals` lists the goals you reached and missed.
- **Goldgrind Check:** the mobs with the most gold per hour, globally or for your level; a click leads to the best spot.
- **Old Quest Check:** all grey quests of your log in one list, abandoned with one click; opens by itself when the log is (nearly) full.

### Dungeons
- **Group Check** before a dungeon: durability, bags, drinks, class items, distance to the entrance; switch between the dungeons of your level.
- **Dungeon Check:** the dungeon quests of every dad with where they start and an arrow to the giver, rewards scored for you, class quests only for your class, the best boss loot for you (with boss levels) and the arrow to the entrance with how to get in. Covers the new Forever dungeons too (Drowned City, Krol'dok Stronghold, Alcaz Island Prison, Hyjal Summit and more).
- **Dungeon window:** time, XP from mobs, coins looted, bosses and rares crossed out when dead, boss loot on hover; folds to one line; a reset button (with a question first) starts it again from zero.
- **End-of-Dungeon Report:** after the last boss every group member as a cheering 3D model on their class colour, with a title and the stat behind it, level, DPS / HPS for the run and the bosses with their share, kicks, damage taken, deaths and items won (blue+); items dropped next to the bosses, arrows page through the reports; dungeon name with run length, bosses down and deaths; the same for all dads in the group. In raids (10, 20, 40 players, also a raid group in a dungeon) your own group stands as models and everybody is in a table below (click a column head to sort, mouse wheel scrolls, hover for all numbers); titles go to the dads and the 8 best others, the report comes after the last boss, a raid left earlier lands in the Report Check. A button at the bottom middle hides the report and shows it again. The **Report Check** (trophy icon in the check bar or `/omq reports`) lists the saved runs of the character you play; "All characters" in its top left corner shows every character. After a boss kill (dungeon or raid) a chat line tells you when you beat your own DPS record on that boss (`/omq report records` lists them).
- **Dungeon map:** M inside a dungeon shows its layout with layer buttons.
- **Dungeon XP card** when you leave: XP inside and XP per hour against your XP per hour outside.
- **Threat meter:** everybody's threat on your target, in dungeons or also solo with your pet; as the tank you see who pulls the aggro off you.
- **Roll view:** replaces the game's roll window and the roll chat lines: a small view on the left with one card per item, Need / Greed / Pass buttons, a time bar, your roll and the highest roll (green when you are in front), + lists every roll, several items at once; the winner line stays in the chat. Drag the item icon in move mode.
- **Upgrade arrows:** a green arrow on items that are an upgrade for you, a blue one for another dad, in bags, bank, loot, rolls, merchants and quest rewards.
- **Progress Check:** the milestone timeline of your class and the dungeons, and the quest zones by level.
- **BiS Check:** the pre-raid best-in-slot items of your spec (Pre-Raid BiS or Realistic), where each comes from, which dungeons and quests are worth it at your level; a click puts an item on a shopping list or sets the arrow. Two more tabs show the best enchant per slot and a full raid consumables list, each with a cheaper choice and shopping list support.

### Finding your way
- **Arrows** to class and profession trainers, vendors, repair, flight masters, mailboxes, inns, banks, auction houses, map pins, the meeting point, your corpse and map coordinates (`/omq 24.1 65.1`). The arrow follows a route over the walkable ground and names flights ("fly from A to B"); Shift at the flight master flies there.
- **Quest givers on the world map:** a "!" for every quest you can take right now, with level, XP and rewards on hover.
- **Warlock summons on the world map:** a button on the world map shows purple dots where warlocks offer summons, with their prices on hover; warlocks with Wuber and with its fork Wyft both show; a click asks the cheapest one and accepts his invite, a card shows while he summons you, and the gold to pay shows next to his trade window. Right click on the button lists all places and prices.
- **Mage portals from the world map:** three city icons next to the summon button whisper the first 3 mages of the portal level in your subzone; a second click asks 3 more.
- **Learned places:** places the dads visit are learned and shared, also in the new Forever zones.
- **Ore and herb glow** for miners and herbalists: a glow, sparkles or a beam of light when you come near.

### Alert cards
Small cards that act with one click; right click hides a card until solved, Shift + right click for 5 minutes.
- Train new skills (what is new and what it costs), profession training and the tools a profession needs, unspent talent points.
- Spells not on an action bar, placed with one click.
- Missing buffs, auras, shields, armors, imbues and poisons; a stranger buffed you: one click buffs back.
- Elixirs, scrolls, buff food, stones and oils (never, always or in dungeons); buffs of the same value never stack.
- Repair, drinks and a low-mana reminder (mages conjure water), low ammo.
- Dungeon quests you could still take when you leave a town or flight master.
- Pet basics: hunters call, revive and feed their pet; warlocks summon one of their last demons. A card switches the pet's Growl autocast off in group dungeons, raids, battlegrounds and arenas, and on again in the open world.
- Class cards: Soulstone request for healers, Ghost Wolf for shamans, Shadowform for priests, own Soulstone and Healthstone for solo warlocks, Find Minerals / Find Herbs, Battle Shout.
- **Low life call:** a dad at low life shows healers a red card with a sound; one click casts the emergency heal.
- **Enemy players nearby:** a warning card with name, level and class, a click targets and pings him for the group, a counter on the minimap icon.
- **Rare scanner:** a sound and a card when a rare mob shows up, a click targets it and puts the skull on it, the group gets it too; a world map button shows where the zone's rares spawn.
- **PvP numbers on enemy nameplates:** how often you or your group killed him, how often he killed you, how often he killed the other dads.
- **Shadow Word: Death kill glow** (priests) and **Overpower mark** on the mob that dodged (warriors).
- Weapon set button that swaps between your two weapon sets, also in a fight; the bag key also opens the reagent bag.
- **Equipment set button:** with two or more sets in the game's Equipment Manager, a button right of the weapon set button shows your set's icon; a click puts on the next set, Shift-click stores the gear you wear now in the shown set (out of a fight only).
- **Set items greyed out in the bags:** items of your equipment sets look a little greyed out in your bags and their tooltip names the set, so you see which blue and purple gear you may sell or disenchant. OMQ never sells them itself.
- **Trinket bar:** the trinkets in your bags as icons, one click puts one on; in a fight it shows your two worn trinkets and a click uses them.
- **Ring menu:** a key of your own opens a ring of icons around the mouse pointer: hearthstone, your fastest mount (100 % when your riding skill allows it), your best food, drink and buff food, your consumables (elixirs, oils, stones, scrolls) and your class travel spells. An editor (/omq ring edit or the options) switches entries on or off, sets the order and takes your own items, spells and macros by drag and drop. Click an icon, or (option) hold the key, point the mouse at an icon and let go; a short tap of the key mounts.
- **Talent Plan:** plan your talent points ahead in a window from the check bar, starting from a recommended levelling build for your spec (click a talent to add it, right click to remove, drag to reorder). Save your own builds and pick them from a list; each talent group (dual spec) has its own plan. Once the plan is activated, at a new level the talent card names the next planned point and learns it with one click; with several free points (after a respec) nothing is learned automatically.
- **Bags full while looting:** a card offers the cheapest grey or white stack in your bags; one click throws it away and loots the item, Ctrl + click shows the next one. Set items, flips, shopping list items, quest items and your supplies are never offered.

### Crafting
- **Crafting profit** in the profession window, the cheapest skill-up recipe by cost and by profit, and every recipe's skill-up chance.
- **Profession Check** (`/omq prof`): what each crafting profession costs to skill to 75, 150, 225 and 300 with auction prices, and the gold that comes back.
- **Skill Route:** which recipe to make how often up to 300, the current step with one-click crafting, or the cheapest plan with shopping lists for the next skill-ups.
- **Who needs what:** who in the group needs a crafting material and who carries the materials of a recipe.
- **Profession cooldowns** of all your characters (transmutes, Mooncloth, Salt Shaker, ...).
- Trainer recipes show the crafted item in a second tooltip.

### Auction house, vendor and gold
- **Price scan** of the whole auction house every 4 hours, plus the vendor prices you have seen; every tooltip shows the stack price, the auction, vendor and disenchant value, and with Shift the nearest vendor that sells it.
- **Owned by your characters:** every item tooltip lists how many pieces each of your characters on this realm has in its bags and bank (bank as of its last bank visit), with a total.
- **Scan sharing:** a full auction scan goes to the other dads over the guild, slowly in the background, to everyone whose prices are older than 2 hours; the tooltip says whose scan a price is from. A **Scan** button at the bottom right of the auction house window starts a scan by hand and shows when the newest scan is from and whose it is.
- **Price history:** 14 days of day prices from the scans; the tooltip shows the growth of the last week, the **History Check** (check bar or Alt + click an item) draws the price, the quantity on offer and the vendor price of the last 14 days. Search in German or English; **Shift-Space** opens a small, movable quick search (from 3 letters on): items with their current price, mobs with their gold per kill, bosses with their level, dungeons with their entrance zone, zones and places (Ashenvale, Camp Taurajo ...), quests (done/in log/open), navigator places (trainers, weapon masters, bank, auction house ...) with their distance, capitals and dads (online/offline, "dads" invites all of them); Enter opens the History Check, the drops of a mob or boss or the Dungeon Check, asks mages for a portal to the capital, invites the dad, opens the quest in the log / leads you to its giver, or starts the navigator (also to a zone or place).
- **Auction helper:** everything worth more on the auction house, posted with one click each.
- **Flip helper** (switch it on per character under Options > Interface, then the Flip button in the auction helper): finds green gear with a good suffix that sells far under its usual price, buys it with one click (search profiles by level, Snacks near the vendor price, Dual Spec 38-40, and the combined profiles 10-60, Snacks n Special and All); the lock next to Search repeats the search every 5 seconds, also while you look at the other flip tabs and adds new finds to the list and posts it again for up to three times the price. Blacklist (done flips that went to the vendor or the enchanter land there by themselves, with the reason), a vendor alert for flips that did not sell, and stats by profile, suffix, armor type, slot and time of day. Green gear of your own that is no flip yet is listed at the bottom of Select Sell - a left click makes it a flip. Each flip shows its last decision (posted, or why it stays) in its tooltip. Done flips (for the vendor or the enchanter) have a reddish background in the bags; the Buy search says how many items the blacklist hid, and the blacklist's temp lines say where the pieces are (bags, AH, mail). The Stats tab starts with four big icon values: worth by AH, worth by vendor, your flip auctions on the AH and profit today. It also shows your average margin, per sale and after losses, and the average time to sale for 2 h and 8 h auctions. The Time view lists "hours to sell": how many sold items stood 0-2, 2-4, ... 60+ hours in the AH in total (all returns included), with their share, how many took at least that long, and the average profit. The 24h button in the Stats tab opens a report of the last 24 hours: a graph with sales per hour (green bars), the gold of your flips on the AH (blue curve) and the profit (yellow curve), with an hour table below; hovering an hour lists what sold. In the Buy list a green arrow up marks items you made a profit with in the past, a red arrow down items you lost money on (sale minus relist fees minus price paid), and your 20 most profitable items have a gold frame. All limits are in the Flip options tab.
- **Shopping lists** for all your characters, bought item by item with one button; intermediates bought finished when cheaper.
- **Buy tab:** consumables by level bracket and class under a price limit, plus your own consumables added with a search box (saved per character), and the **Upgrades tab** with the best three upgrades per gear slot.
- **Disenchant** as a third way next to vendor and auction house: send to your enchanter or disenchant with one click.
- **Vendor helper:** automatic repair, selling of grey and worthless items, buying water and ammo; bought-back items and crafting materials are never sold automatically.
- **Your characters on the XP bar:** level, gold and place of every character with the gold total.
- **Mob Drops** (`/omq drops`, Enter on a mob in the Shift-Space quick search, a click on a WoWkedex tile, the loot bag icon in the check bar, or Alt + left click on a mob, its corpse or the target portrait): what every mob dropped for you and the dads, with chance, pieces per drop, vendor value and auction value, the coins as their own row, plus its value per kill (vendor and AH) and count / kills (everyone's kills / yours); search by German or English name and sorting; bosses also list their possible loot, greyed until it dropped. The drops are shared with the other dads (only what changed), so the chances count everyone's corpses.

### Healing and click casting
- Shift-click heals for healers on the party frames, click bindings keep their exact rank.
- Click casting on your own resource display, also solo.

### Comfort
- Quests accepted and turned in automatically at the NPC, the best reward marked by item score.
- Quest item tooltips name their quests with level, zone and state.
- Spell Preview: a spellbook tab with the spells and costs of the coming levels; DPM/HPM in mana spell tooltips.
- **Bars options tab:** switch every icon of the check bar, the run bar (each run, each dungeon and raid, still only in its level range) and the guidance bar on or off; the Progress Check leaves the check bar at level 60 unless you keep it.
- **Dad UI:** the shared interface of the dads with one click per character; your old UI can be restored.
- Zone of a player next to his whispers (known from group, friends, guild, Dungeon Browser or his OMQ, else a click on [Where?] asks with /who) and in a second tooltip when hovering players in the Dungeon Browser.
- **Notes:** Ctrl + right click on the minimap icon (or `/omq notes`) opens a notepad with several notes, each with a title; lines with `- ` or `1. ` become lists. Saved as you type, the same notes on all your characters.
- Chat filter with a window for the hidden messages, hide the objective tracker, sounds, guided tour (`/omq tour`).
- Collected error reports from the dads for the addon's maintainer.

## Forever Journey and the minigames

Until now these were a surprise for the dads; now everybody knows.

### Unlocks
Some features open step by step, each with its own unlock card, a fanfare and a hint where to find it:

| When | Feature |
|---|---|
| Level 5 | Bets, Area Run |
| Level 10 | Forever Journey, Grind Run |
| Level 13 | Dungeon Check |
| Level 15 | Dad Duel |
| Level 20 | Spell Rhythm |
| First flight master | Flight Quiz |
| First capital city | Auction Helper |
| First profession learned | Profession Helper |
| First dungeon entered | Threat Meter |

Features that are not open yet are hidden in the options and in `/omq features`. Characters that are already past a step get their cards one after another.

### Forever Journey
From level 10 (minimap quick options) every step of your character becomes a **Journey card**. The journal has tabs for Leveling, Foes, Quests, Places, NPCs, Comrades, Dungeons, PvP, Feats, Mishaps and Summary (level 60). Cards come in item quality colors; locked cards and tabs lie face down, so you see that something exists but not what. Progress shows in the tooltip, and a new card grows from the middle of the screen with a sound.

- **Tracking:** kills per mob, killing blows, deaths and who killed you, quests, places, NPCs, dungeons, bosses, gear loot and more, all kept per character.
- **Flex:** share a card with the dads; it pops up next to their minimap icon, the hover shows how it was earned and whether they have it.
- **Counter:** a dad who owns the flexed card can left-click to counter; then the flexer rests for 5 minutes.

### Dad Duel (level 15)
2 to 5 dads, five rounds. Every dad gets three random foes from his own kill history and picks one in secret; the round's starter calls a stat (Level, Kills, Killing Blows, Rarity, Daring, Veteran, Grudge, Loyalty), then the 3D models are revealed and the best value wins the point. Ties end in sudden death. Duel cards go to their own journal tab.

### Spell Rhythm (level 20)
A rhythm game with your own spells: the notes run into a hit zone and you press the keys of your action bars (mouse buttons and wheel count too). Four self-made songs (Slow Brain, Average Reaction, PhD Required, Dad Mode), Easy / Medium / Hard with 3, 5 or 8 of your most used spells, best percent per mode. Started from the flight invite or the check bar.

### Flight Quiz
On every flight: five questions about your own journey (your kills, loot, places, spells), answers revealed at once, real game tooltips on item and spell answers. How well do you know yourself?

### Bets
Bet gold against the other dads; decided automatically, debts paid by mail. `/omq bet sim` simulates bets.

## Install

Download the latest `OneMoreQuest_vX.Y.Z.zip` from [Releases](../../releases), unzip it into the `Interface/AddOns` folder of your WoW Forever installation and `/reload`.
With WowUp: "Install from URL" and paste the address of this repository; WowUp then keeps it up to date.

In the game: `/omq help` lists the commands, `/omq features` lists everything the addon does; right click on the minimap icon opens the quick options, Shift + right click all options.

## License

GPL-3.0, see [LICENSE](LICENSE). Uses map and quest data from [Questie / QuestieDB](https://github.com/Questie/QuestieDB) (GPL-3.0), the skill-up thresholds of [SkillUp Forever](https://github.com/cjber/skillup-forever) by cjber (GPL-3.0), and a walking network, an 8-yard walkable ground raster and Forever data (spawns, quest givers, vendors, boss loot, VMaNGOS respawn times for the grind spots) from [Factoruide](https://github.com/brouznouf/factoruide) (code MIT, data GPL-3.0). The Spell Rhythm songs are self-made. The pictures of five new Forever dungeons (Media/DungeonMaps) come from Forever Dungeon Atlas by Trapdoor (GPL-3.0), used with the author's consent; the pictures themselves are by Icy Veins and Warcraft Tavern. The classic dungeon maps are the game's own map art. The warlock summons speak the open network protocol of [Wuber](https://github.com/WuberAddon/wuber) by Anita Lift (GPL-3.0-only) and listen on the channels of its fork [Wyft](https://github.com/tidewarden/Wyft) by tidewarden (GPL-3.0); no Wuber or Wyft code, name, logo or art is included.
