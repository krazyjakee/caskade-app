#!/usr/bin/env python3
"""Verify 64-bit native libraries in Android bundles are 16 KB page aligned.

Google Play rejects apps targeting Android 15+ whose arm64-v8a or x86_64
shared libraries have a LOAD segment alignment below 16 KB (#29). Pass one or
more `.apk` / `.aab` paths; every `lib/{arm64-v8a,x86_64}/*.so` inside must
have all PT_LOAD segments aligned to at least 0x4000.
"""

from pathlib import Path
import struct
import sys
import zipfile

CHECKED_ABIS = ("arm64-v8a", "x86_64")
MIN_ALIGN = 0x4000
PT_LOAD = 1


def load_alignments(data: bytes) -> list[int]:
    """Returns p_align of every PT_LOAD segment in a 64-bit ELF image."""
    if data[:4] != b"\x7fELF":
        raise ValueError("not an ELF file")
    if data[4] != 2:
        raise ValueError("not a 64-bit ELF file")
    endian = "<" if data[5] == 1 else ">"
    phoff = struct.unpack_from(endian + "Q", data, 0x20)[0]
    phentsize, phnum = struct.unpack_from(endian + "HH", data, 0x36)
    aligns = []
    for index in range(phnum):
        base = phoff + index * phentsize
        p_type = struct.unpack_from(endian + "I", data, base)[0]
        if p_type == PT_LOAD:
            aligns.append(struct.unpack_from(endian + "Q", data, base + 0x30)[0])
    return aligns


def check_bundle(path: Path) -> list[str]:
    problems = []
    checked = 0
    with zipfile.ZipFile(path) as bundle:
        for name in bundle.namelist():
            parts = name.split("/")
            if len(parts) < 3 or not name.endswith(".so"):
                continue
            if parts[-2] not in CHECKED_ABIS or parts[-3] != "lib":
                continue
            checked += 1
            try:
                aligns = load_alignments(bundle.read(name))
            except (ValueError, struct.error) as err:
                problems.append(f"{path.name}:{name}: {err}")
                continue
            if not aligns:
                problems.append(f"{path.name}:{name}: no LOAD segments")
            bad = [a for a in aligns if a < MIN_ALIGN]
            if bad:
                problems.append(
                    f"{path.name}:{name}: LOAD alignment {', '.join(hex(a) for a in bad)} < {hex(MIN_ALIGN)}"
                )
    if checked == 0:
        problems.append(f"{path.name}: no {'/'.join(CHECKED_ABIS)} libraries found")
    elif not problems:
        print(f"{path.name}: {checked} 64-bit native libraries are 16 KB aligned")
    return problems


def main() -> None:
    if len(sys.argv) < 2:
        print(__doc__, file=sys.stderr)
        sys.exit(2)
    problems = []
    for arg in sys.argv[1:]:
        problems += check_bundle(Path(arg))
    for problem in problems:
        print(f"::error::{problem}", file=sys.stderr)
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
