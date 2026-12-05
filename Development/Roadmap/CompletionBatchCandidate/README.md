# Integrated development checkpoint

This overlay is based on installed Merchant Observation r5. It combines
Auto-Collect readiness retries, bounded mineral Auto-Harvest, and passive
observation of positive item-trade credit events at GameplayLib.ChangeCredits and PlayerData.OnCreditsChanged. The two records may report the same transaction and must not be summed. Offline tests passed.
The overlay has not been deployed.

When the full test batch is ready, exercise ordinary pickups with Auto-Collect
off and on, then activate Auto-Harvest near an ordinary mineral deposit and
verify mining stops when disabled. After arming the observer at an item shop,
a single manual sale can correlate the item credit event with cargo/credit
deltas. The game may call the credit function without passing through its
reflected wrapper. The observer does not execute sales.

Remaining implementation gates: an authoritative merchant transaction;
restoration of fixed custom attributes on item reconstruction; and correct
catalyst removal/replacement including original attribute values. This is an
internal checkpoint rather than the completed release batch.

Based on EVERSPACE 2 Cheat Menu by Jackzxy123, Nexus mod 19.
