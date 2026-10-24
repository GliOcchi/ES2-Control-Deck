# Focused runtime queue

The user only needs to play the requested scenario and report completion. The
agent handles backups, package installation and direct UE4SS.log inspection.
Do not ask for all tests at once; review each result before preparing the next.
Do not overwrite the installed XP experiment while the user is away.

1. **Installed XP 0.4.0** — confirm build/default OFF messages and bridge 6/6.
   With a character below the normal XP cap, Ctrl+Alt+F8 enables both XP options
   at 2x. Defeat an ordinary near-level enemy and one at least four levels lower,
   then Ctrl+Alt+F9 disables both and defeat one ordinary control enemy. Review
   actual XP before/after and computed reward; AddXP's native false return does
   not establish failure. Keep old Numpad5 threshold probing disabled.
2. **Staged loot 0.5.0** — only after XP review and with a closed game, back up
   saves/mod files and use the verified native installer with kind loot. Leave
   XP OFF for this test. Enable both loot options at 2x with Ctrl+Alt+F6 before
   entering a fresh area, so lists are generated under the new settings. Compare
   ordinary near/low-level NPCs, disable with Ctrl+Alt+F7 and use a fresh area for
   the control. Judge scope/logs and natural generation, not exact small-sample
   pickup counts. Existing generated lists and fixed/unique drops are controls.
3. **Auto-Collect readiness** — install only its isolated Lua overlay after
   backing up stable main.lua. Test natural pickups with OFF and ON, rapid
   OFF/ON and travel around initialization. Inspect retained one-shot behavior,
   full inventory handling and ordinary container interaction. Restore stable
   main.lua before another independent Lua candidate.
4. **Equipment native level phase (candidate r3)** — use spare unequipped ordinary equipment,
   a nearby level, then equip/unequip, travel and reload. Confirm native level
   recalculation, correct selection and persistence. Attribute/catalyst editing
   is not part of this candidate. Restore stable script afterward.
5. **Bounded attribute range phase (candidate r2)** — use a spare unequipped item with no affix,
   chip or catalyst. Adjust one eligible native range position, then inspect the
   game's tooltip and travel/save reload. Reject changed attribute/item forms;
   native readback alone does not prove save persistence. Restore stable script.
6. **Auto-Harvest** — begin near one spare ordinary mineral node, leave
   Auto-Collect OFF, compare OFF/ON within 2 km and inspect native pickups/yield.
   Test OFF and travel cancellation. Read capped native-event samples. Restore
   stable script afterward.

Confirmed user priority: after XP and loot, test equipment level, attributes
and the future catalyst phase before automatic collection/harvest. The numbered
independent scenarios above describe available tests, not a mandate to run
Auto-Collect first. Native validation remains required; do not mix candidates. Existing
stable material scrolling, hotkeys and partial-container checks remain required
regression observations where the edited monolith is installed.


Additional separate candidates, after reward validation and editor priority:
- CatalystInspectorCandidate: query installed/native compatible catalysts on two
  different unequipped spare items. Check localized names, no player cargo/resource
  changes, explicit refresh and travel/selection refusal. No installation/removal.
- ContainerWorldCandidate: inspect an ordinary and streamed-level crate, partial
  collection and travel. Confirm real current-world crates remain listed and
  template/foreign-world entries are absent. No native opened/interaction writes.

The ordered equipment track is level r3, attribute r2, catalyst inspection,
then a future justified catalyst mutation phase. Each overlay is independent.


Integrated equipment pass: EquipmentEditorCandidate combines reviewed level,
attribute and read-only catalyst controls in one main.lua overlay. Stage after
focused component results: level before attributes, then catalyst inspection.
Verify cross-tool cancellation, original cargo-row button placement and usual
material/hotkey/travel/save regressions. Do not combine overlays by copying files.
