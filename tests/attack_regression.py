"""Check who the C64 blames for a stack, online and solo, and the hit itself."""

from __future__ import annotations

import json
import os
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build/attack-regression"
EMULATOR = Path(
    os.environ.get("EMU198X_C64")
    or Path(
        os.environ.get("EMU198X_DIR", Path.home() / "Projects/198x/Emu198x/emu198x")
    )
    / "target/release/emu198x-c64"
)
STATE, END, PLAY, DRAW, NOBODY, ME = 7, 9, 1, 2, 255, 2


def state(turn, waiting):
    p = bytearray(48)
    p[4] = waiting
    p[17:21] = turn.to_bytes(4, "big")
    return STATE, p, turn, waiting


def end(turn, seat, kind):
    p = bytearray(48)
    p[0], p[1] = seat, kind
    p[10:14] = turn.to_bytes(4, "big")
    return END, p, turn, seat


# Each step is a message, then who should be red and how many hits so far.
# We are seat 2 throughout.
CASES = {
    "a stack grows as it goes round, then lands on us": [
        (state(1, 0), NOBODY, 0),
        (state(2, 2), NOBODY, 0), (end(2, 0, PLAY), 0, 0),
        (state(3, 4), NOBODY, 0), (end(3, 1, PLAY), 1, 0),
        (state(4, 0), NOBODY, 0), (end(4, ME, DRAW), NOBODY, 1),
    ],
    "it lands on somebody else": [
        (state(1, 0), NOBODY, 0), (state(2, 5), NOBODY, 0), (end(2, 3, PLAY), 3, 0),
        (state(3, 0), NOBODY, 0), (end(3, 4, DRAW), NOBODY, 0),
    ],
    "an ordinary draw is not a hit": [
        (state(1, 0), NOBODY, 0), (state(2, 0), NOBODY, 0), (end(2, ME, DRAW), NOBODY, 0),
    ],
    "a red jack takes some off, and the blame stays": [
        (state(1, 0), NOBODY, 0), (state(2, 10), NOBODY, 0), (end(2, 5, PLAY), 5, 0),
        (state(3, 5), 5, 0), (end(3, 6, PLAY), 5, 0),
    ],
    "the turn ends before its state arrives": [
        (state(1, 0), NOBODY, 0), (end(2, 4, PLAY), NOBODY, 0), (state(2, 2), 4, 0),
        (end(3, ME, DRAW), 4, 0), (state(3, 0), NOBODY, 1),
    ],
    "a resync repeats everything": [
        (state(1, 0), NOBODY, 0), (state(2, 2), NOBODY, 0), (end(2, 0, PLAY), 0, 0),
        (state(2, 2), 0, 0), (end(2, 0, PLAY), 0, 0),
        (state(3, 0), NOBODY, 0), (end(3, ME, DRAW), NOBODY, 1),
        (state(3, 0), NOBODY, 1), (end(3, ME, DRAW), NOBODY, 2 - 1),
    ],
    "a turn went missing, so nobody is named": [
        (state(1, 0), NOBODY, 0), (state(3, 5), NOBODY, 0), (end(3, 6, PLAY), NOBODY, 0),
        (state(4, 10), NOBODY, 0), (end(4, 7, PLAY), 7, 0),
        (state(6, 5), NOBODY, 0),
    ],
    "joining part way through": [
        (state(40, 5), NOBODY, 0), (end(40, 6, PLAY), NOBODY, 0),
        (state(41, 0), NOBODY, 0), (end(41, ME, DRAW), NOBODY, 1),
    ],
    "the turn number carries into its second byte": [
        (state(255, 0), NOBODY, 0), (state(256, 2), NOBODY, 0), (end(256, 1, PLAY), 1, 0),
    ],
}

SOURCE = """!source "src/main.asm"
* = $9000
!macro patch .at, .to {
 lda #$4c
 sta .at
 lda #<.to
 sta .at+1
 lda #>.to
 sta .at+2
}
fixture_start:
 jsr init_buffers
 jsr screen_init
 +patch transport_available, always
 +patch rubp_receive, receive
 +patch rubp_validate, always
 +patch hit_start, count_hit
 +patch reconnect_mark_response, nothing
 lda #<messages
 sta from
 lda #>messages
 sta from+1
 lda #<$7000
 sta log
 lda #>$7000
 sta log+1
next_message:
 lda from
 sta zp_ptr2
 lda from+1
 sta zp_ptr2+1
 ldy #0
 lda (zp_ptr2),y
 beq messages_done
 cmp #1
 bne +
 jsr attack_reset        ; a new case
 lda #0
 sta hits
 sta AT_TURN
 sta AT_TURN+1
+ lda #2
 sta zp_my_index
 jsr check_network       ; the real message handling
 lda ATTACKER
 jsr write_log
 lda hits
 jsr write_log
 clc
 lda from
 adc #65
 sta from
 bcc next_message
 inc from+1
 jmp next_message
messages_done:
 ; Whole solo games, with the computer playing our seat as well.
 +patch redraw_game, record
 +patch solo_human_turn, solo_ai_turn
 +patch solo_ask_players, players
 +patch solo_show_result, nothing
 lda #<$4000
 sta log
 lda #>$4000
 sta log+1
 lda #0
 sta hits
play_again:
 lda #NOBODY
 sta ATTACKER
 jsr solo_run
 inc games
 lda log+1
 cmp #$60
 bcc play_again
 ; The hit itself, one look at the border per clock tick.
 sei
 lda #$4c
 sta hit_start
 lda #<real_hit
 sta hit_start+1
 lda #>real_hit
 sta hit_start+2
 cli
 jsr hit_init
 jsr hit_start
 ldx #0
border: lda $a2
- cmp $a2
 beq -
 lda $d020
 and #15
 sta $7800,x
 inx
 cpx #60
 bne border
 lda games
 sta $78fe
 lda #$aa
 sta $78ff
halt: jmp halt

always: lda #0
nothing: rts
count_hit: inc hits
 rts
games: !byte 0
seats: !byte 2
players: inc seats
 lda seats
 cmp #9
 bcc +
 lda #2
 sta seats
+ rts
receive:
 lda from
 sta zp_ptr2
 lda from+1
 sta zp_ptr2+1
 ldy #64
- lda (zp_ptr2),y
 sta SERIAL_RX_BUF-1,y
 dey
 bne -
 lda #0
 rts
record:
 lda SK_CURRENT_PLAYER
 jsr write_log
 lda SK_PENDING_DRAWS
 jsr write_log
 lda ATTACKER
 jsr write_log
 lda hits
write_log:
 sta log_byte
 tya
 pha
 lda log
 sta zp_ptr2
 lda log+1
 sta zp_ptr2+1
 ldy #0
 lda log_byte
 sta (zp_ptr2),y
 inc log
 bne +
 inc log+1
+ pla
 tay
 rts
log_byte: !byte 0
from: !byte 0,0
log: !byte 0,0
hits: !byte 0
real_hit:
"""


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    subprocess.run(["make"], cwd=ROOT, check=True)
    # The hit is patched out while blame is being counted, so keep a clean copy
    # of it to run at the end.
    attack = (ROOT / "src/attack.asm").read_text()
    body = attack[attack.index("hit_start:\n") + len("hit_start:\n") : attack.index("; Wait for the hit")]
    source = SOURCE + body + "\nmessages:\n"
    for steps in CASES.values():
        for i, ((kind, payload, *_), _, _) in enumerate(steps):
            head = bytes([1 if i == 0 else 2]) + b"RACH\x02" + bytes([kind]) + bytes(10)
            source += " !byte " + ",".join(map(str, head + payload)) + "\n"
    source += " !byte 0\n"
    asm, symbols, prg = (OUT / n for n in ("fixture.asm", "fixture.sym", "fixture.prg"))
    asm.write_text(source)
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
        {"action": "run_frames", "frames": 6000},
    ] + [{"action": "memory_read", "addr": a, "len": 256}
         for a in [0x7000, 0x7800, *range(0x4000, 0x6000, 256)]]))
    result = subprocess.run(
        [str(EMULATOR), "--headless", "--rom-dir",
         str(Path.home() / ".emu198x/roms/commodore-c64"), "--load", str(prg),
         "--script", str(script)],
        capture_output=True, text=True, timeout=120, check=False,
    )
    assert result.returncode == 0, result.stderr
    online, border, *solo = [
        row["bytes"] for row in json.loads(result.stdout)["observations"]
        if row["kind"] == "memory_read"
    ]
    assert border[255] == 0xAA, "Attack fixture did not complete"

    at = 0
    for name, steps in CASES.items():
        for i, (_, attacker, hits) in enumerate(steps):
            assert online[at : at + 2] == [attacker, hits], (
                f"{name}, step {i + 1}: blamed {online[at]} with {online[at + 1]} hits, "
                f"expected {attacker} with {hits}"
            )
            at += 2

    # Solo: work the blame out again here from who played and what was waiting.
    log = sum(solo, [])
    turns = [log[i : i + 4] for i in range(0, len(log), 4)]
    blamed = landed = 0
    for (seat, before, by, hits), (_, after, now, hits_now) in zip(turns, turns[1:]):
        if (seat, before, by) != (0, 0, NOBODY) or after or now != NOBODY:
            expected = NOBODY if not after else seat if after > before else by
            assert now == expected, f"solo: {before} to {after} by {seat}, blamed {now}"
            blamed += after > before
        # A stack that vanishes on our turn landed, unless a red jack ended it.
        if hits_now != hits:
            assert (hits_now - hits) % 256 == 1 and seat == 0 and before and not after, "solo: false hit"
            landed += 1
    assert blamed > 100 and landed > 3, f"too few attacks to judge: {blamed}, {landed}"

    looks = border[:60]
    flashes = sum(b == 2 and a != 2 for a, b in zip([0] + looks, looks))
    assert flashes == 2 and looks[-1] == 0, f"border: {looks}"
    print(f"Attack regression passed: {len(CASES)} online cases, {blamed} solo attacks "
          f"over {border[254]} games, {landed} hits, two flashes")


if __name__ == "__main__":
    main()
