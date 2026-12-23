; =============================================================================
; ATTACK MODULE
; =============================================================================
; Who has sent the stack that is waiting to be picked up, and what it feels
; like when it lands on you.
;
; Online, none of this asks what a card does. The host says how many cards are
; waiting after every turn and who took that turn. If the number went up, they
; did it. If cards were waiting and I drew, they landed on me. That needs two
; states one turn apart, so after a gap nobody is named: better no name than
; the wrong one.

NOBODY          = $ff

ATTACKER        = $c328         ; seat shown in red, or NOBODY
AT_TURN         = $c329         ; low two bytes of the latest state's turn
AT_WAITING      = $c32b         ; cards waiting after that turn
AT_BEFORE       = $c32c         ; and after the turn before it
AT_FOLLOWS      = $c32d         ; set while those are one turn apart and unsettled
AT_END_TURN     = $c32e         ; the latest TURN_END's turn
AT_END_SEAT     = $c330
AT_END_KIND     = $c331         ; 0 once it has been used

AT_FROM         = $c33d         ; who was to blame before the latest state
HIT_BY          = $c332         ; who last made us pick up, or NOBODY
HIT_CARDS       = $c333         ; and how many; 0 once it is old news

KIND_PLAY       = 1
KIND_DRAW       = 2

attack_reset:
        lda #NOBODY
        sta ATTACKER
        lda #0
        sta AT_WAITING
        sta AT_FOLLOWS
        sta AT_END_KIND
        sta HIT_CARDS
        rts

; -----------------------------------------------------------------------------
; A GAME_STATE has been parsed, and is still in the receive buffer. Its turn is
; read from there: OBSERVED_TURN is only kept when the host sends a state hash.
; -----------------------------------------------------------------------------
attack_state:
        ldx SERIAL_RX_BUF+PAYLOAD_START+20
        ldy SERIAL_RX_BUF+PAYLOAD_START+19
        cpx AT_TURN
        bne .as_new
        cpy AT_TURN+1
        beq .as_resolve         ; the same turn again, for a resync
.as_new:
        lda ATTACKER
        sta AT_FROM
        lda AT_WAITING
        sta AT_BEFORE
        lda PENDING_DRAWS
        sta AT_WAITING
        inc AT_TURN             ; is this the very next turn?
        bne +
        inc AT_TURN+1
+       lda #0
        cpx AT_TURN
        bne +
        cpy AT_TURN+1
        bne +
        lda #1
+       sta AT_FOLLOWS
        stx AT_TURN
        sty AT_TURN+1
        ; Keep the name only while the same stack shrinks or stands still.
        tax
        beq .as_forget
        lda AT_WAITING
        beq .as_forget
        cmp AT_BEFORE
        beq .as_resolve
        bcc .as_resolve
.as_forget:
        lda #NOBODY
        sta ATTACKER
.as_resolve:
        jmp attack_resolve

; -----------------------------------------------------------------------------
; A TURN_END is in the receive buffer. It may come before or after its state.
; -----------------------------------------------------------------------------
attack_turn_end:
        lda SERIAL_RX_BUF+PAYLOAD_START
        sta AT_END_SEAT
        lda SERIAL_RX_BUF+PAYLOAD_START+1
        sta AT_END_KIND
        lda SERIAL_RX_BUF+PAYLOAD_START+13
        sta AT_END_TURN
        lda SERIAL_RX_BUF+PAYLOAD_START+12
        sta AT_END_TURN+1

attack_resolve:
        lda AT_FOLLOWS
        beq .ar_done
        lda AT_END_TURN
        cmp AT_TURN
        bne .ar_done
        lda AT_END_TURN+1
        cmp AT_TURN+1
        bne .ar_done
        ldx AT_END_KIND
        beq .ar_done
        lda #0
        sta AT_END_KIND
        sta AT_FOLLOWS          ; settled: a repeat must not hit us twice
        cpx #KIND_DRAW
        beq .ar_drew
        cpx #KIND_PLAY
        bne .ar_done
        lda AT_BEFORE
        cmp AT_WAITING
        bcs .ar_done            ; the stack did not grow
        lda AT_END_SEAT
        sta ATTACKER
.ar_done:
        rts
.ar_drew:
        lda AT_BEFORE
        beq .ar_done            ; an ordinary draw
        lda AT_END_SEAT
        cmp zp_my_index
        bne .ar_done
        lda AT_BEFORE
        sta HIT_CARDS
        lda AT_FROM
        sta HIT_BY
        jmp hit_start

; -----------------------------------------------------------------------------
; The hit: two slow red flashes of the border and a falling, sour buzz.
;
; It runs from the KERNAL's clock interrupt, so the game never waits for it and
; the modem's bytes keep arriving. Two flashes in half a second is deliberate:
; quick red flashing can trigger seizures, and more than three a second is the
; usual limit.
; -----------------------------------------------------------------------------
HIT_TICKS       = 32            ; about half a second

hit_init:
        php
        sei
        lda #0
        sta hit_left
        sta $d404               ; quiet, if a restart cut one short
        sta $d40b
        lda #<hit_irq
        sta $0314
        lda #>hit_irq
        sta $0315
        plp
        rts

hit_start:
        php
        sei
        lda #0
        sta $d404               ; let go of both voices, so they start afresh
        sta $d40b
        lda #8                  ; a square wave for the second
        sta $d40a
        lda #$09                ; no attack, quick fade
        sta $d405
        sta $d40c
        lda #$a0
        sta $d406
        sta $d40d
        lda #$0f
        sta $d418
        lda #$21                ; sawtooth
        sta $d404
        lda #$41                ; square, a sour semitone away
        sta $d40b
        lda #HIT_TICKS
        sta hit_left
        plp
        rts

; Wait for the hit to finish. For solo games, which have no line to listen to.
hit_wait:
        lda hit_left
        bne hit_wait
        rts

hit_irq:
        lda hit_left
        beq .hi_done
        dec hit_left
        beq .hi_end
        lsr
        lsr
        lsr                     ; four parts: red, black, red, black
        and #1
        tax
        lda hit_border,x
        sta $d020
        lda hit_left            ; both pitches fall together
        lsr
        clc
        adc #3
        sta $d401
        sta $d408
        lda #0
        sta $d400
        lda #$90
        sta $d407
        jmp $ea31
.hi_end:
        lda #COL_BLACK
        sta $d020
        lda #$20
        sta $d404
        lda #$40
        sta $d40b
.hi_done:
        jmp $ea31

hit_border: !byte COL_BLACK, COL_RED
hit_left: !byte 0
