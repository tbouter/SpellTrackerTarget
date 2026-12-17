# Spell Tracker Target — Planned Fixes

Identified during the read-only double-check at commit `8c4bc9a` (v4.7.1, WoW Forever, Interface `16001`).

## Items to Fix

1. **Stale Summon Hawk bar after toggling tracking (`SpellTrackerTarget/Core.lua`, lines 685 & 691)**
   - While **Summon Hawk timers** (`trackHawk`) is turned off, `OnTotemUpdate` and `OnPlayerCast` ignore slot changes, so `hawkSlots` goes stale.
   - Turning tracking back on can briefly re-show a hawk that already died until its 18-second estimate expires.
   - **Fix direction:** Clear `hawkSlots` when `trackHawk` is toggled off and/or resync slots when toggled back on.

2. **Single delayed nameplate recenter retry (`SpellTrackerTarget/Core.lua`, lines 1049–1057)**
   - `RecenterSoon` schedules only one delayed retry at `0.2` seconds.
   - If an enemy nameplate still isn't available at `0.2` seconds, the bars remain at the normal anchor until another nameplate or target event fires.
   - **Fix direction:** Allow a bounded retry loop (e.g., a few short ticks) while an enemy target is active and `attachNameplate` is enabled, stopping as soon as the plate attaches or the target clears.
