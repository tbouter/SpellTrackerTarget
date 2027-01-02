Spell Tracker Target  (version 4.8.4, for WoW Forever, interface 16001 and 16002)
====================

Shows the debuffs you put on an enemy target as bars that drain over time.
Works for every class, in and out of combat. Friendly targets show nothing.
Hunters also get a bar for each Summon Hawk (up to 2). A hawk's bar goes
away when that hawk dies.

ORDER (bottom to top)
- The 2 bottom spots are for your hawks.
- Above them: your debuffs, the one with the most time left first.
- No hawks out: the debuffs move down into those spots, and move up again
  when a hawk is summoned.
- Turn off "Grow upward" to flip the whole list (hawks on top).

WoW Forever hides debuff times from addons in combat and blocks the combat
log. So this addon uses Blizzard's own aura bars (AuraContainer): the game
fills the bars and drains them itself.

INSTALL
1. Close WoW.
2. Delete any old "SpellTrackerTarget" folder in your AddOns folder.
3. Unzip. Put the "SpellTrackerTarget" folder in your WoW Forever
   Interface\AddOns folder.
4. Start WoW. Turn the addon on in the AddOns list on the character screen.

SETTINGS
- Type /stt, or open Esc > Options > AddOns > Spell Tracker Target.
- Bar length, height, spacing, max bars, bar texture, sort order,
  font, font size, outline, debuff color, hawk color, only my spells,
  Summon Hawk timers, icons, bar background, grow upward,
  show only in combat, hide tooltip in combat, per-character settings.

COMMANDS
/stt         open or close the settings window
/stt test    show or hide sample bars
/stt unlock  show a blue box so you can drag the bars
/stt lock    lock again
/stt reset   reset settings
/stt debug   status log in a copy window (Ctrl+A, Ctrl+C). Also saved in
             WTF\Account\<account>\SavedVariables\SpellTrackerTarget.lua
             after /reload or logout (look for "debugLog").

ABOVE THE NAMEPLATE (on by default)
- The bars sit on top of your enemy target's nameplate and move with it.
  Swap targets and they jump to the new enemy.
- Needs enemy nameplates turned on (V key).
- No nameplate (enemy far away, off screen, or a dungeon where Blizzard
  locks nameplates for addons): the bars use their normal spot.
- On a nameplate the list always grows upward.
- Settings: "Size on nameplate (%)", "Height above nameplate",
  "Center on enemy" (on by default; centers over the health bar plus the
  level box) and "Left / right" (moves the bars
  sideways when "Center on enemy" is off).
- "Max bars on nameplate" (default 5) keeps the mob visible.
- "Hawks on nameplate too": off keeps hawk bars at the normal spot.
- "Test bars" also show on the nameplate when an enemy is targeted.
- "Hide Blizzard debuff icons" (on by default) turns off Blizzard's own
  debuff icons on enemy nameplates. Buff and crowd-control icons stay.
  Your old setting is saved; turning the option off puts it back.
  Note: if you disable the whole addon in the AddOns list, it cannot
  undo this. Turn "Debuffs" back on in Options > Nameplates (enemy NPC
  and enemy player auras).
- Turn off "Show above enemy nameplate" for a fixed spot only.

ICON MODE
- "Icon mode" shows square icons with a clock sweep instead of bars,
  in a centered row (hawks get their own row). "Icon size" sets the size.


PROFILE
- With "Per-character settings" on: "Copy to shared" saves this
  character's setup as the shared one, "Copy from shared" loads it.

MOVE THE BARS
- This sets the normal spot (used when there is no nameplate).
- Open Edit Mode (Esc > Edit Mode). A blue box shows. Drag it.
- Click the blue box (without dragging) to open the settings.
- Or press "Unlock" in /stt, drag, then right-click to lock.

SUMMON HAWK
- Each hawk sits in one of the game's totem slots (the icons under your
  portrait). The addon reads those slots, so the game itself runs the
  timer, also in combat. When a hawk dies, its bar goes away.
- Hawk bars use the "Summon Hawk" spell icon.
- The bar shows when the hawk lands (about 1 second after the cast).

NOTES
- Size, font, color and texture changes wait until you leave combat.
- Hover a bar to see the spell tooltip (can be hidden in combat).
