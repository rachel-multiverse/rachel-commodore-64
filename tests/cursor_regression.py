"""Moving the cursor redraws only a few cards. Check that nothing is missed.

Every step through hands of each layout, wrapping both ways, and marking every
card, must leave exactly the picture that dealing the whole hand afresh does.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build/cursor-regression"
EMULATOR = Path(
    os.environ.get("EMU198X_C64")
    or Path(
        os.environ.get("EMU198X_DIR", Path.home() / "Projects/198x/Emu198x/emu198x")
    )
    / "target/release/emu198x-c64"
)
# Three columns a card, two, then two rows: the smallest and largest of each.
# Shared between emulators, because each one takes a while.
HANDS = [[32], [24, 12, 3, 2, 1], [18, 17, 13]]

SOURCE = """!source "src/main.asm"
* = $9000
fixture_start:
 jsr init_buffers
 jsr screen_init
 ldx #31
- txa
 asl
 asl
 asl
 eor #$4b
 and #$c7
 ora #2
 sta MY_HAND,x
 dex
 bpl -
next_hand:
 ldx hand
 lda hands,x
 bne +
 lda #$aa
 sta $70ff
halt: jmp halt
+ sta zp_hand_count
 lda #0
 sta from
next_card:
 lda #0
 sta step
next_step:
 jsr clear_selected_cards
 lda from
 sta zp_cursor_pos
 jsr draw_hand
 lda from
 sta hand_from
 ldx step                ; 0 = right, 1 = left, 2 = mark this card
 bne +
 clc
 adc #1
 cmp zp_hand_count
 bcc go
 lda #0
 beq go
+ dex
 bne mark
 sec
 sbc #1
 bcs go
 lda zp_hand_count
 sbc #0
go: sta zp_cursor_pos
 jmp move
mark: tax
 inc SELECTED_CARDS,x
move:
 jsr tick
 jsr move_cursor
 lda $a2
 sec
 sbc $70f0
 cmp $70f1
 bcc +
 sta $70f1               ; slowest move
+ jsr checksum
 lda sum
 sta moved
 lda sum+1
 sta moved+1
 lda #0
 sta block_x
 lda #15
 sta block_y
 lda #40
 sta block_w
 lda #8
 sta block_h
 lda #FELT
 ldx #TILE_BLANK
 jsr fill_block
 jsr tick
 jsr draw_hand
 lda $a2
 sec
 sbc $70f0
 cmp $70f2
 bcc +
 sta $70f2               ; slowest whole hand
+ jsr checksum
 inc $70f3
 bne +
 inc $70f4
+ lda sum
 cmp moved
 bne wrong
 lda sum+1
 cmp moved+1
 beq right
wrong:
 ldx $70f5
 cpx #60
 bcs right
 lda zp_hand_count
 sta $7000,x
 lda from
 sta $7001,x
 lda step
 sta $7002,x
 inx
 inx
 inx
 stx $70f5
right:
 inc step
 lda step
 cmp #3
 beq +
 jmp next_step
+ inc from
 lda from
 cmp zp_hand_count
 beq +
 jmp next_card
+ inc hand
 jmp next_hand

tick: lda $a2
- cmp $a2
 beq -
 lda $a2
 sta $70f0
 rts

; The picture and the colours of rows 15 to 22.
checksum:
 lda #0
 sta sum
 sta sum+1
 sei
 lda #$35
 sta $01
 lda #0
 sta zp_ptr1
 lda #$f2
 sta zp_ptr1+1
 ldx #11
 ldy #$c0
 jsr add
 lda #$ce
 sta zp_ptr1+1
 ldx #2
 ldy #$58
 jsr add
 lda #$37
 sta $01
 cli
 rts
add: lda (zp_ptr1),y
 clc
 adc sum
 sta sum
 adc sum+1
 rol
 adc #0
 sta sum+1
 iny
 bne add
 inc zp_ptr1+1
 dex
 bne add
 rts
sum: !byte 0,0
moved: !byte 0,0
hand: !byte 0
from: !byte 0
step: !byte 0
"""


def check(hands: list[int]) -> tuple[int, int, int]:
    """Returns how many moves were checked, and the slowest move and whole hand."""
    out = OUT / f"to-{hands[0]}"
    out.mkdir(parents=True, exist_ok=True)
    asm, symbols, prg = (out / n for n in ("fixture.asm", "fixture.sym", "fixture.prg"))
    asm.write_text(SOURCE + "hands: !byte " + ",".join(map(str, hands)) + ",0\n")
    subprocess.run(
        [os.environ.get("ASM198X", "asm198x"), "--dialect", "acme", "--prg", "-I", ".",
         str(asm), f"--sym={symbols}", "-o", str(prg)],
        cwd=ROOT, check=True, stdout=subprocess.DEVNULL,
    )
    entry = re.search(r"^fixture_start\s*=\s*\$([0-9a-fA-F]+)", symbols.read_text(), re.M)
    assert entry, "Missing assembled entry point"
    binary = bytearray(prg.read_bytes())
    binary[2:15] = bytes([0x0D, 8, 10, 0, 0x9E]) + str(int(entry[1], 16)).encode() + bytes(3)
    prg.write_bytes(binary)
    script = out / "session.json"
    script.write_text(json.dumps([
        {"action": "run_frames", "frames": 200},
        {"action": "type_string", "text": "RUN\n", "hold_frames": 2, "settle_frames": 60},
        {"action": "run_frames", "frames": 5500},
        {"action": "memory_read", "addr": 0x7000, "len": 256},
    ]))
    result = subprocess.run(
        [str(EMULATOR), "--headless", "--rom-dir",
         str(Path.home() / ".emu198x/roms/commodore-c64"), "--load", str(prg),
         "--script", str(script), "--screenshot", str(out / "final.png")],
        capture_output=True, text=True, timeout=160, check=False,
    )
    assert result.returncode == 0, result.stderr
    page = [r["bytes"] for r in json.loads(result.stdout)["observations"]
            if r["kind"] == "memory_read"][0]
    checked = page[0xF3] + 256 * page[0xF4]
    assert page[255] == 0xAA, f"Fixture did not complete {hands}: {checked} checked"
    wrong = [tuple(page[i : i + 3]) for i in range(0, page[0xF5], 3)]
    assert not wrong, f"(cards, cursor, right/left/mark) left a stale picture: {wrong}"
    assert checked == 3 * sum(hands), checked
    return checked, page[0xF1], page[0xF2]


def main() -> None:
    subprocess.run(["make"], cwd=ROOT, check=True, stdout=subprocess.DEVNULL)
    with ThreadPoolExecutor() as pool:
        checked, move, whole = zip(*pool.map(check, HANDS))
    assert max(move) <= 6, f"moving the cursor took {max(move)}/60 s"
    print(f"Cursor regression passed: {sum(checked)} moves and marks match a fresh hand; "
          f"slowest {max(move)}/60 s, against {max(whole)}/60 s for the whole hand")


if __name__ == "__main__":
    main()
