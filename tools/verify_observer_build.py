"""Verify observer identity/fingerprints against the local on-disk game, without attaching."""
import hashlib
import json
import re
import struct
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = (root / "native/ES2RewardsNative/src/observed_build.hpp").read_text(encoding="utf-8")
image_path = Path(sys.argv[1])
image = image_path.read_bytes()
expected = re.search(r'sha256\[\]\s*=\s*"([0-9a-f]{64})"', source).group(1)
actual = hashlib.sha256(image).hexdigest()
assert actual == expected, "Executable SHA256 mismatch"
pe = struct.unpack_from("<I", image, 0x3c)[0]
section_count = struct.unpack_from("<H", image, pe + 6)[0]
sections_start = pe + 24 + struct.unpack_from("<H", image, pe + 20)[0]
sections = [struct.unpack_from("<8sIIIIIIHHI", image, sections_start + i * 40) for i in range(section_count)]
targets = re.findall(r'\{L"([^"]+)",\s*(0x[0-9a-f]+),\s*\{([^}]+)\}', source)
assert len(targets) == 4
grant_data = bytes(int(x,16) for x in re.findall(r"0x[0-9a-f]+", next(t[2] for t in targets if t[0]=="xp.grant")))
assert grant_data[4:7] == bytes.fromhex("488b0d")
assert 0x60779c0 + 11 + struct.unpack_from("<i",grant_data,7)[0] == 0x9957938
verified = []
for name, value, data in targets:
    rva = int(value, 16)
    expected_bytes = bytes(int(x, 16) for x in re.findall(r"0x[0-9a-f]+", data))
    section = next(s for s in sections if s[2] <= rva and rva + len(expected_bytes) <= s[2] + s[3])
    assert section[9] & 0x20000000, "Target is not in an executable section"
    offset = section[4] + rva - section[2]
    assert len(expected_bytes) == 32 and image[offset:offset + 32] == expected_bytes, name + " fingerprint mismatch"
    verified.append({"name": name, "rva": value, "bytes_verified": 32})
xp_source = (root / "native/ES2RewardsNative/src/xp_build.hpp").read_text(encoding="utf-8")
xp_rvas = {"entry": 0x38b9f89, "cold": 0x38b9f68, "gates": 0x1651a8a}
for size, name, data in re.findall(r'array<unsigned char,(\d+)> (\w+)\{([^}]+)\}', xp_source):
    rva = xp_rvas[name]
    expected_bytes = bytes(int(x, 16) for x in re.findall(r"0x[0-9a-f]+", data))
    assert len(expected_bytes) == int(size)
    section = next(s for s in sections if s[2] <= rva and rva + len(expected_bytes) <= s[2] + s[3])
    assert section[9] & 0x20000000
    offset = section[4] + rva - section[2]
    assert image[offset:offset + len(expected_bytes)] == expected_bytes, name + " XP fingerprint mismatch"
    verified.append({"name": "xp.policy." + name, "rva": hex(rva), "bytes_verified": len(expected_bytes)})
assert len(verified) == 7
loot_source = (root / "native/ES2RewardsNative/src/loot_build.hpp").read_text(encoding="utf-8")
loot_rvas = {name:int(value,16) for name,value in re.findall(r'(\w+)_rva=(0x[0-9a-f]+)',loot_source)}
loot_regions = {}
for size, name, data in re.findall(r'array<unsigned char,(\d+)> (\w+)\{([^}]+)\}',loot_source):
    rva=loot_rvas[name]
    expected_bytes=bytes(int(x,16) for x in re.findall(r"0x[0-9a-f]+",data))
    assert len(expected_bytes)==int(size)
    section=next(s for s in sections if s[2]<=rva and rva+len(expected_bytes)<=s[2]+s[3])
    assert section[9]&0x20000000
    offset=section[4]+rva-section[2]
    assert image[offset:offset+len(expected_bytes)]==expected_bytes,name+" loot fingerprint mismatch"
    loot_regions[name]=(rva,expected_bytes)
    verified.append({"name":"loot.policy."+name,"rva":hex(rva),"bytes_verified":len(expected_bytes)})
assert len(loot_regions)==11
def relative_target(name,instruction_offset,instruction_length,displacement_offset):
    rva,data=loot_regions[name]
    return rva+instruction_offset+instruction_length+struct.unpack_from("<i",data,displacement_offset)[0]
assert relative_target("predicate_call",3,5,4)==loot_rvas["harmless_entry"]
assert relative_target("quantity_call_1",38,5,39)==loot_rvas["generator_entry"]
assert relative_target("quantity_call_2",41,5,42)==loot_rvas["generator_entry"]
assert relative_target("is_espawn",9,5,10)==loot_rvas["pawn_class"]
assert relative_target("is_espawn",26,5,27)==loot_rvas["is_child"]
assert relative_target("is_player",18,5,19)==loot_rvas["is_espawn"]
assert loot_rvas["harmless_return"]==loot_regions["predicate_call"][0]+8
returns=tuple(int(x,16) for x in re.findall(r"0x[0-9a-f]+",re.search(r'generator_returns\{([^}]+)\}',loot_source).group(1)))
assert returns==tuple(loot_regions[name][0]+len(loot_regions[name][1]) for name in ("quantity_call_1","quantity_call_2"))
# Confirm these full helper/caller fingerprints contain no loader-rebased immediates.
reloc_rva,reloc_size=struct.unpack_from("<II",image,pe+24+112+5*8)
section=next(s for s in sections if s[2]<=reloc_rva<s[2]+s[3])
position=section[4]+reloc_rva-section[2]
end=position+reloc_size
while position+8<=end:
    page,block=struct.unpack_from("<II",image,position)
    if not block: break
    for at in range(position+8,position+block,2):
        entry=struct.unpack_from("<H",image,at)[0]
        if entry>>12:
            fixup=page+(entry&0xfff)
            assert not any(start<=fixup<start+len(data) for start,data in loot_regions.values()),"ASLR-dependent code guard"
    position+=block
report = {"exe_sha256": actual, "verified_targets": verified,
          "limits": "On-disk validation only. Runtime entry ownership is checked separately by the DLL."}
out = root / "validation/observer_build_identity.json"
out.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
print(json.dumps(report, indent=2))
