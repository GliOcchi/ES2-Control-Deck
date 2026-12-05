"""Save narrow disassembly ranges from the local EXE and its matching DIA symbol map."""
import argparse
import hashlib
import json
import re
import struct
import subprocess
from pathlib import Path

TARGETS = {
    "ULootDropComponent::execOwnerHealthDepleted", "ULootDropComponent::InitLootDrop",
    "ULootDropComponent::DropLoot", "ULootDropComponent::InitializeComponent",
    "UXPComponent::execOwnerHealthDepleted", "UXPComponent::OwnerHealthDepleted",
    "UXPComponent::InitializeComponent", "UGameplayLib::AddXP",
    "UPlayerData::AddXP", "UGameplayLib::GetItemLevelForLootDrop",
    "UGameplayLib::IsHarmlessNPCForPlayer", "AESPawn::PostInitializeComponents",
    "AESPawn::BeginPlay",
    "UHealthComponent::TakeDamage",
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("exe", type=Path)
    parser.add_argument("dumpbin", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    image = args.exe.read_bytes()
    pe = struct.unpack_from("<I", image, 0x3C)[0]
    base = struct.unpack_from("<Q", image, pe + 24 + 24)[0]
    symbols = {}
    for path in args.output.glob("native_reward_symbols*.tsv"):
        for line in path.read_text(encoding="utf-8-sig").splitlines():
            cols = line.split("\t")
            if len(cols) == 4 and cols[3] in TARGETS:
                symbols[cols[3]] = (int(cols[1], 16), int(cols[2], 16))
    if set(symbols) != TARGETS:
        raise SystemExit("Missing DIA targets: " + repr(TARGETS - set(symbols)))
    folder = args.output / "disassembly"
    folder.mkdir(exist_ok=True)
    manifest = {"exe": str(args.exe), "exe_sha256": hashlib.sha256(image).hexdigest(),
                "preferred_image_base": hex(base), "ranges": [],
                "limitations": "Offline static evidence only; RVAs are not validated runtime hook addresses."}
    ranges = [(name, rva, size) for name, (rva, size) in sorted(symbols.items())]
    # Cold fragment reached by the XP death handler's conditional branches.
    # Boundaries checked in dumpbin output: all paths return to the primary handler.
    ranges.append(("UXPComponent_OwnerHealthDepleted_cold", 0x38B9F50, 0x118))
    for name, rva, size in ranges:
        result = subprocess.run([str(args.dumpbin), "/nologo", "/disasm",
                                 f"/range:0x{base+rva:X},0x{base+rva+size-1:X}", str(args.exe)],
                                capture_output=True, check=True)
        text = result.stdout.decode("utf-8", errors="replace").replace("\r\n", "\n")
        filename = name.replace("::", "_") + ".asm.txt"
        (folder / filename).write_text(text, encoding="utf-8")
        calls = [line.strip() for line in text.splitlines() if re.search(r"\bcall\s", line)]
        manifest["ranges"].append({"name": name, "rva": hex(rva), "length": hex(size),
                                   "file": filename, "calls": calls})
    (folder / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"exe_sha256": manifest["exe_sha256"], "ranges": len(ranges),
                      "output": str(folder.resolve())}))


if __name__ == "__main__":
    main()
