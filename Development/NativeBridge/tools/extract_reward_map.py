"""Extract reflection evidence from an existing UE4SS JMap; never attach to the game."""
import argparse
import hashlib
import json
from pathlib import Path


TARGETS = [
    "/Script/ES2.ESPawn",
    "/Script/ES2.LootDropComponent",
    "/Script/ES2.LootDropComponent:InitLootDrop",
    "/Script/ES2.LootDropComponent:OwnerHealthDepleted",
    "/Script/ES2.LootDropComponent:DropLoot",
    "/Script/ES2.LootDropComponent:AddLootFromItems",
    "/Script/ES2.LootDropComponent:AddLootToDrop",
    "/Script/ES2.LootDropComponent:EmptyLootToDrop",
    "/Script/ES2.LootDropComponent:GetTotalLootDropAmount",
    "/Script/ES2.XPComponent",
    "/Script/ES2.XPComponent:OwnerHealthDepleted",
    "/Script/ES2.GameplayLib:AddXP",
    "/Script/ES2.GameplayLib:GetItemLevelForLootDrop",
    "/Script/ES2.GameplayLib:SpawnPickups",
    "/Script/ES2.PickupEntry",
    "/Script/ES2.FixedLootEntry",
    "/Script/ES2.NPCLevelingData",
    "/Script/ES2.EGainCondition",
    "/Script/ES2.ELootType",
    "/Script/ES2.Default__LootDropComponent",
    "/Script/ES2.Default__XPComponent",
]


def strip_addresses(value):
    if isinstance(value, dict):
        return {k: strip_addresses(v) for k, v in value.items()
                if k not in {"address", "vtable", "func", "children", "script"}}
    if isinstance(value, list):
        return [strip_addresses(v) for v in value]
    return value


def property_type(prop):
    return prop.get("struct", prop.get("property_class", prop["type"]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("jmap", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    raw = args.jmap.read_bytes()
    data = json.loads(raw.decode("utf-8-sig"))
    objects = data["objects"]
    missing = [path for path in TARGETS if path not in objects]
    if missing:
        raise SystemExit("Missing expected reflection targets: " + ", ".join(missing))
    result = {
        "source": str(args.jmap.resolve()),
        "sha256": hashlib.sha256(raw).hexdigest(),
        "metadata": data["metadata"],
        "object_count": len(objects),
        "limits": [
            "Historical reflection snapshot, not a verified native call graph.",
            "Absolute addresses and function pointers deliberately excluded.",
            "Function pointers may already be redirected by installed hooks.",
            "Offsets document the dump only; do not use as unchecked runtime layouts.",
        ],
        "objects": {path: strip_addresses(objects[path]) for path in TARGETS},
    }
    args.output.mkdir(parents=True, exist_ok=True)
    (args.output / "reward_reflection.json").write_text(
        json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    lines = ["# Reward reflection signatures", "", "Source SHA256: " + result["sha256"], ""]
    for path in TARGETS:
        obj = objects[path]
        if obj["type"] != "Function":
            continue
        lines.extend(["## " + path, "", "Flags: " + obj.get("function_flags", ""), "",
                      "Parameter storage size: " + str(obj.get("properties_size")), "",
                      "| Parameter | Type | Offset | Size | Return |",
                      "| --- | --- | ---: | ---: | --- |"])
        for prop in obj.get("properties", []):
            lines.append(f"| {prop['name']} | {property_type(prop)} | {prop['offset']} | "
                         f"{prop['size']} | {'yes' if 'CPF_ReturnParm' in prop.get('flags', '') else ''} |")
        lines.append("")
    (args.output / "reward_signatures.md").write_text("\n".join(lines), encoding="utf-8")
    print(json.dumps({"objects": len(objects), "targets": len(TARGETS),
                      "sha256": result["sha256"], "output": str(args.output.resolve())}))


if __name__ == "__main__":
    main()
