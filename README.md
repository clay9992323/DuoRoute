# Duo Route

A step-by-step dungeon quest guide for WoW Forever, made for an Alliance hunter and paladin playing together. It shows the next stop, who needs which quest, and an arrow to the right person. In a party, both guides stay on the same stop. Pins and lines on the minimap and world map show the shortest order to see everyone.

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
