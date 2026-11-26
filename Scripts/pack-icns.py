#!/usr/bin/env python3
"""Pack PNG icon sizes into the standard PNG-backed ICNS container."""

from pathlib import Path
from struct import pack
import sys

folder = Path(sys.argv[1])
destination = Path(sys.argv[2])
types = {
    16: b"icp4",
    32: b"icp5",
    64: b"icp6",
    128: b"ic07",
    256: b"ic08",
    512: b"ic09",
    1024: b"ic10",
}
chunks = []
for size, kind in types.items():
    payload = (folder / f"icon_{size}.png").read_bytes()
    if not payload.startswith(b"\x89PNG\r\n\x1a\n"):
        raise ValueError(f"Invalid PNG: {size}")
    chunks.append(kind + pack(">I", len(payload) + 8) + payload)
body = b"".join(chunks)
destination.write_bytes(b"icns" + pack(">I", len(body) + 8) + body)
