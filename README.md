# Duo Route

A step-by-step dungeon quest guide for WoW Forever, made for an Alliance hunter and paladin playing together. It shows the next stop, who needs which quest, and an arrow to the right person. In a party, both guides stay on the same stop. Pins and lines on the minimap and world map show the shortest order to see everyone.

## Using the guide

The gold outline marks the current action. Pink is the paladin and green is the hunter. Colored dots show who still needs a step. The quest log column shows slots used and the limit. The guide warns you when the current pickups need more space. It never abandons quests or deletes items.

![Dalaran pickups and Scarlet Monastery progress with sample party data](docs/leveling-preview.png)

- Open **Next steps** to see what comes next. Click a row to inspect it and point the arrow there when a waypoint is available. Click the gold box to return to automatic directions.
- Open **Pickups** to see the destination of each quest, or **Dungeon checks** to compare progress during a run. All four Dalaran pickups at stop 11 count in Leveling. Use the mouse wheel or page buttons for long lists.
- Click the dungeon title to jump to a run. **Both of us** moves both guides. Choose **Just me** before browsing on your own.
- Click the minus button for a compact tracker. Click the stop count to resume the route or the sync status to refresh party progress.

For both sets of counts, use this build on both characters. In a shared party, the addon exchanges quest log totals, available route objective counts and mallet status over the addon channel. The guide shows `--` when a count is unavailable. A partner running 2.5 can still share basic quest status.

## Install

1. Download **DuoRoute-Setup.cmd** from the [latest release](https://github.com/clay9992323/DuoRoute/releases/latest).
2. Double-click it. If Windows shows a warning, choose **More info**, then **Run anyway**.
3. Start WoW and type `/duoroute`.

The setup file finds WoW Forever, installs the addon, and checks for a new version each time you sign in to Windows. If WoW is open, it waits until you close it. Double-click the file again to check right away.

It only downloads from this page and only changes the `DuoRoute` addon folder. You can open it in Notepad to read what it does.

**Prefer to do it by hand?** Download `DuoRoute.zip` and extract it into `World of Warcraft\_forever_\Interface\AddOns`.

**To stop automatic updates:** press Windows+R, enter `shell:startup`, and delete **Duo Route Updater**.

## Commands

- `/duoroute` shows or hides the guide
- `/duoroute leveling` switches between the full route and the stops with the best XP for the paladin
- `/duoroute 22` jumps to a stop
- `/duoroute map` turns the map pins and route lines on or off
- `/duoroute arrow` says what the arrow is doing
- `/duoroute reset` puts the window and arrow back
