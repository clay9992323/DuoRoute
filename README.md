# Duo Route

A step-by-step dungeon quest guide for WoW Forever, made for an Alliance hunter and paladin playing together. It shows the next stop, who needs which quest, and an arrow to the right person. In a party, both guides stay on the same stop. Pins and lines on the minimap and world map show the shortest order to see everyone.

## Using the guide

The guide opens with one action. It shows where to go, what to do and who to talk to. Your status is on the left. Your partner’s character name and progress appear on the right once you sync. Until you get near the stop, it also says how to travel there. Pink marks the paladin and green marks the hunter. **Not synced** means the guide has no live progress for that player.

![The small guide window, with Details open on the right](docs/leveling-preview.png)

Click the small arrow in the corner (**Details**) to expand the guide. Click it again to return to the same action. Opening Details has no effect on your partner’s guide.

- **Next steps** shows follow-ups. Select a row to inspect it or point the arrow at its waypoint. Click the current action at the top to resume automatic directions.
- **Pickups** lists the dungeon each quest leads to. All four Dalaran pickups at stop 11 count in Leveling. **Dungeon checks** compares progress during a run. Page through long lists with the mouse wheel or page buttons.
- The **Quest log** column shows slots used and the limit. The guide warns when the pickups need more space. It never abandons quests or deletes items.
- Click the dropdown beside the stop number to jump to a dungeon. **Both of us** moves both guides. Select **Just me** to browse on your own.
- Click **Full route** to switch to **Leveling**, or click **Leveling** to switch back. Click the stop count to resume the route or the sync status to request fresh progress.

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
- `/duoroute size 80` makes the window and arrow smaller, or bigger, from 60 to 150
- `/duoroute map` turns the map pins and route lines on or off
- `/duoroute arrow` says what the arrow is doing
- `/duoroute reset` puts the window and arrow back
