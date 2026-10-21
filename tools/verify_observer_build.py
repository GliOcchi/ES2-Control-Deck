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
report = {"exe_sha256": actual, "verified_targets": verified,
          "limits": "On-disk validation only. Runtime entry ownership is checked separately by the DLL."}
out = root / "validation/observer_build_identity.json"
out.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
print(json.dumps(report, indent=2))
