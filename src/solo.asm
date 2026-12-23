; =============================================================================
; SOLO MODE
; =============================================================================
; A complete standalone game: local rules, local opponents, no host and no
; network. Permitted by decision 0006 for the full 2-8 player range the rules
; define.
;
; The kernel below is the C64's own. It is not consulted by the online path,
; which remains render-only with the host authoritative (decision 0003).

        !source "src/solo/state.asm"
        !source "src/solo/random.asm"
        !source "src/solo/hands.asm"
        !source "src/solo/deck.asm"
        !source "src/solo/rules.asm"
        !source "src/solo/turn.asm"
        !source "src/solo/ai.asm"
        !source "src/solo/game.asm"
!if SOLO_SELFTEST {
        !source "src/solo/selftest.asm"
}

; -----------------------------------------------------------------------------
; Seed the deal from whatever the machine can offer that a player cannot
; predict: the jiffy clock has been running since power-on, and the raster line
; is wherever the beam happens to be when the last key was pressed.
; Clobbers: A, X.
; -----------------------------------------------------------------------------
solo_seed_from_machine:
        lda $a0                 ; jiffy clock, high
        sta SK_RANDOM_SEED
        lda $a1
        sta SK_RANDOM_SEED+1
        lda $a2                 ; jiffy clock, low - moves 60 times a second
        sta SK_RANDOM_SEED+2
        lda $d012               ; raster line
        sta SK_RANDOM_SEED+3
        lda $dc04               ; CIA #1 timer A, free-running
        sta SK_RANDOM_SEED+4
        lda $dc05
        sta SK_RANDOM_SEED+5
        lda $d41b               ; SID oscillator 3, noise when voice 3 is set
        sta SK_RANDOM_SEED+6
        lda $a2
        eor $d012
        sta SK_RANDOM_SEED+7
        rts

; -----------------------------------------------------------------------------
; Ask how many seats are at the table. Anything outside 2-8 is ignored rather
; than clamped, so a mistyped key cannot silently start the wrong game.
; Out: A = seat count. Clobbers: A, X, Y.
; -----------------------------------------------------------------------------
solo_ask_players:
        jsr menu_clear
        ldx #9
        ldy #MENU_ROW-1
        lda #<txt_solo_players
        sta zp_ptr1
        lda #>txt_solo_players
        sta zp_ptr1+1
        jsr screen_print_at
        lda #0
.sask_card:                     ; a card for each answer
        sta title_nth
        asl
        asl
        adc title_nth
        adc #3
        sta block_x
        lda #MENU_ROW
        sta block_y
        lda #3
        sta block_w
        sta block_h
        jsr white_card
        lda #COL_WHITE
        sta text_paper
        lda #COL_BLACK
        jsr screen_set_color
        ldx block_x
        inx
        ldy #MENU_ROW+1
        jsr screen_goto
        lda title_nth
        clc
        adc #'2'
        jsr text_out
        jsr text_plain
        lda title_nth
        clc
        adc #1
        cmp #7
        bne .sask_card
        ldy #24
        jsr screen_clear_row
        ldx #1
        ldy #24
        lda #<txt_solo_help
        sta zp_ptr1
        lda #>txt_solo_help
        sta zp_ptr1+1
        jsr screen_print_at
.sask_wait:
        jsr GETIN
        cmp #'2'
        bcc .sask_wait
        cmp #'9'                ; one past '8'
        bcs .sask_wait
        sec
        sbc #'0'
        rts

; -----------------------------------------------------------------------------
; The game is over: the seat still holding cards finishes last.
; -----------------------------------------------------------------------------
solo_show_result:
        ; Find the survivor for the shared result renderer.
        ldx #0
.sres_find:
        txa
        jsr sk_seat_is_out
        beq .sres_found
        inx
        cpx SK_PLAYER_COUNT
        bcc .sres_find
        ldx #0
.sres_found:
        stx WINNER_INDEX
        ldx #MAX_PLAYERS-1
-       lda SK_FINISH_ORDER,x
        sta FINISH_ORDER,x
        dex
        bpl -
        lda SK_FINISH_COUNT
        sta FINISH_KNOWN
        jsr result_pause
        jsr draw_result
        jmp input_wait_key

txt_solo_players:
        !text "HOW MANY AT THE TABLE?"
        !byte 0
txt_solo_help:
        !text "PRESS 2 TO 8"
        !byte 0
