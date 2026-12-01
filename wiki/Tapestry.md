# Tapestry

🇸🇪 [[Läs på svenska|Tapestry på svenska]]

Quest completion as pictures that fill in: every storyline, zone and dungeon is a map painting, and every quest you hand in weaves one more piece of it into colour.

## What it does

Every storyline, zone and dungeon is a **chapter**. Its picture is the zone's own world-map painting, cut into
one piece per quest. Pieces you haven't done are faded and grey; finished ones are in full colour. When the last
quest is handed in, the picture is whole and gets a golden frame.

The window has three tabs:

| Tab | Chapters |
|---|---|
| **Stories** | Hand-picked storylines (listed below), plus your class's quests |
| **Zones** | Every zone and city, with every quest your character can do there: about 40 per faction, sorted by level |
| **Dungeons** | Every dungeon and raid that has quests |

Each chapter only has the quests your race, faction and class can take. Repeatable, profession, holiday and
optional quests (the ones that only send you to someone else) don't count, so every zone can reach 100 %.

| Feature | What it shows / does | When |
|---|---|---|
| Totals | Above the list: how many of the tab's quests you've done and how many pictures are whole | Always, in the window |
| Weaving | Pieces you finished since you last looked fade in with a golden glow | When you open a chapter |
| Piece tooltip | The quest's name and level, whether it's done, and what it asks you to do | When you hover a piece |
| Next up | The story's next quest is outlined in gold and written under the picture | Always |
| Turn-in note | A small note at the top of the screen: *"A new piece is woven: 5 of 18."*, with the zone's progress too. Click it to open the chapter | When you hand in a quest that belongs to a chapter |

**The storylines** (Stories tab): your race's starting zone, then storylines for your faction:

| Both factions | Alliance | Horde |
|---|---|---|
| Zephras Isle (levels 6-13, WoW Forever's own story)<br>Stranglethorn: Big Game Hunter<br>Western Plaguelands<br>Eastern Plaguelands: Darrowshire<br>Blasted Lands: Rakh'likh | Elwynn Forest, Dun Morogh or Teldrassil<br>Darkshore: The Tower of Althalaxx<br>Westfall: The Defias<br>Duskwood: Morbent Fel<br>Duskwood: The Legend of Stalvan<br>Ashenvale: Raene's Cleansing<br>Stormwind: The Missing Diplomat<br>Feralas: Rise of the Silithid | Durotar, Mulgore or Tirisfal Glades<br>The Barrens<br>Orgrimmar: Hidden Enemies<br>Silverpine Forest<br>Hillsbrad: Battle of Hillsbrad<br>Thousand Needles: Final Passage<br>Stranglethorn: Saving Yenniku<br>Arathi Highlands: Trol'kalar |

## Download

| Windows | Linux (Wine / Proton) |
|---|---|
| [Tapestry-Windows.zip](https://github.com/CrissZollo/wow-addons/releases/download/Tapestry-v1.0.0/Tapestry-Windows.zip) | [Tapestry-Linux.zip](https://github.com/CrissZollo/wow-addons/releases/download/Tapestry-v1.0.0/Tapestry-Linux.zip) |

Older versions are on the [releases page](https://github.com/CrissZollo/wow-addons/releases).

## What you need

| | Windows | Linux |
|---|---|---|
| WoW Forever | Installed through Battle.net | Installed through Battle.net inside Heroic, Lutris, Steam (Proton), Bottles or Wine |
| Anything else | Nothing: the download includes everything | Python 3.8 or newer for the installer and the updater (most distributions have it already) |

## Install

- **Windows:** extract the zip, double-click **Install Tapestry.bat**, restart WoW. Step by step: [Install on Windows → Tapestry](Install-on-Windows#tapestry)
- **Linux:** extract the zip, run `bash install.sh`, restart WoW. Step by step: [Install on Linux → Tapestry](Install-on-Linux#tapestry)

## Check that it works

- On the character screen, click **AddOns**: **Tapestry** is ticked.
- In the game there's a small map button at the edge of the minimap. Click it, or type `/tapestry`: the
  window opens with your chapters on the left and a picture on the right.
- Quests you already did before installing count right away, so a character who has played a while
  already has coloured pieces.

## Using it

| In game | |
|---|---|
| `/tapestry` or the minimap button | Open or close the window (**Esc** closes it too) |
| Click **Stories**, **Zones** or **Dungeons** | Switch lists |
| Click a chapter on the left | Show its picture. Scroll the list with the mouse wheel |
| Hover a piece | See its quest |
| Drag the minimap button | Move it around the minimap |
| `/tapestry minimap` | Hide or show the minimap button |
| `/tapestry replay` | Weave every finished piece in again, just for the show |

## Settings

None. The window remembers the last chapter you looked at for each character, and the position of the minimap button.

## Updating

Automatic: the Addon Updater installs new versions, see [[Automatic Updates]]. New chapters arrive the same way.

## Uninstalling

Delete the `Tapestry` folder in `_forever_/Interface/AddOns`. The Addon Updater then stops updating it ([[Automatic Updates]]).

## Known limitations

- The quest data comes from Questie's WoW Forever database, which is still being filled in: a few quests may be
  missing, or listed in a zone where they can't be done. If a zone gets stuck below 100 %, hover the grey pieces
  to see what's left, and report a quest that doesn't exist.
- The PvP quests on Darkspear Islands and battleground quests aren't included.
- Dungeons have no map paintings in WoW Forever, so a dungeon's picture is the zone it's in (the Deadmines shows Westfall).
- Tested on Linux (Heroic); not yet on a Windows PC. If a picture stays empty or plain brown, report which chapter.
- More: [[Platform Differences]] and [[Troubleshooting]].
