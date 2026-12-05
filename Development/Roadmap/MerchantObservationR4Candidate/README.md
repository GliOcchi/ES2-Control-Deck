# Merchant observation test batch

Lua overlay for the installed EMP Charges batch. Includes collapsible cheat sections and recipe feedback.

Open the native item shop at a station. In Control Deck Actions, press ARM SALE OBSERVER, close the Control Deck and make one ordinary sale of a spare item using the native shop. The observer records eligible post-call events for up to two minutes and at most sixteen callbacks. If registration is unavailable, report the on-screen status. The observer does not execute a sale.

Arming snapshots cargo totals by template and current credits. The observer compares them with the first non-feasibility callback and stops if the station, player or ship inventory changes. Make the sale the first inventory operation after arming. Treat the comparison as diagnostic evidence. Live hook delivery and output marshalling remain unverified. Verify widget lifetime, slot roles and feasibility semantics before adding mutations.

Based on EVERSPACE 2 Cheat Menu by Jackzxy123, Nexus mod 19.

Revision 3 skips empty cargo slots and logs the baseline refusal reason.

Revision 4 supplies the required docking flag. Docking animations do not count as docked.
