"""Check that a byte arriving as we start to send cannot turn receiving back on."""

from __future__ import annotations

import json
import os
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build/serial-regression"
EMULATOR = Path(
    os.environ.get("EMU198X_C64")
    or Path(
        os.environ.get("EMU198X_DIR", Path.home() / "Projects/198x/Emu198x/emu198x")
    )
    / "target/release/emu198x-c64"
)

# The real interrupt handler runs each time, on an idle line. Only the routine
# that unmasks the interrupt is replaced, by one that counts.
SOURCE = """!source "src/main.asm"
* = $9000
fixture_start:
 sei
 jsr init_buffers
 jsr serial_init
 lda #0
 sta armed
 lda #$4c
 sta serial_rx_arm
 lda #<count_arm
 sta serial_rx_arm+1
 lda #>count_arm
 sta serial_rx_arm+2
 lda #$7f
 sta CIA2_ICR
 lda CIA2_ICR
 jsr byte_arrives        ; while listening: unmasks again
 lda armed
 sta $c800
 jsr serial_rx_disable
 jsr byte_arrives        ; as we start to send: stays masked
 lda armed
 sta $c801
 jsr serial_rx_enable    ; finished sending: listening again
 lda armed
 sta $c802
 jsr byte_arrives
 lda armed
 sta $c803
 lda rx_ring_head
 sta $c804
 lda #$aa
 sta $c8ff
halt: jmp halt
byte_arrives:
 lda #>arrived
 pha
 lda #<arrived
 pha
 php
 jmp serial_rx_nmi
arrived:
 rts
count_arm:
 inc armed
 rts
armed: !byte 0
"""


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    subprocess.run(["make"], cwd=ROOT, check=True)
    asm, symbols, prg = (OUT / n for n in ("fixture.asm", "fixture.sym", "fixture.prg"))
    asm.write_text(SOURCE)
    subprocess.run(
        [os.environ.get("ASM198X", "asm198x"), "--dialect", "acme", "--prg", "-I", ".",
         str(asm), f"--sym={symbols}", "-o", str(prg)],
        cwd=ROOT, check=True,
    )
    entry = re.search(r"^fixture_start\s*=\s*\$([0-9a-fA-F]+)", symbols.read_text(), re.M)
    assert entry, "Missing assembled entry point"
    binary = bytearray(prg.read_bytes())
    binary[2:15] = bytes([0x0D, 8, 10, 0, 0x9E]) + str(int(entry[1], 16)).encode() + bytes(3)
    prg.write_bytes(binary)
    script = OUT / "session.json"
    script.write_text(json.dumps([
        {"action": "run_frames", "frames": 200},
        {"action": "type_string", "text": "RUN\n", "hold_frames": 2, "settle_frames": 60},
        {"action": "memory_read", "addr": 0xC8FF, "len": 1},
        {"action": "memory_read", "addr": 0xC800, "len": 5},
    ]))
    result = subprocess.run(
        [str(EMULATOR), "--headless", "--rom-dir",
         str(Path.home() / ".emu198x/roms/commodore-c64"), "--load", str(prg),
         "--script", str(script)],
        capture_output=True, text=True, timeout=60, check=False,
    )
    assert result.returncode == 0, result.stderr
    done, seen = [
        row["bytes"] for row in json.loads(result.stdout)["observations"]
        if row["kind"] == "memory_read"
    ]
    assert done == [0xAA], "Serial fixture did not complete"
    listening, sending, resumed, again, received = seen
    assert listening == 1, "a received byte did not re-arm the interrupt"
    assert sending == 1, "a byte arriving as we start to send turned receiving back on"
    assert (resumed, again) == (2, 3), "receiving did not resume after sending"
    assert received == 3, f"the handler kept {received} of 3 bytes"
    print("Serial regression passed: receiving stays off while we send, and resumes after")


if __name__ == "__main__":
    main()
