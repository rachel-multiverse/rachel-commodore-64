; =============================================================================
; RESULTS MODULE
; =============================================================================
; Who finished where. Nobody wins Rachel: one player finishes last, and
; PLAYER_WON's WinnerIndex is that player.

RESULT_ROW      = 5

; Leave the last card on the table long enough to see it.
result_pause:
        jsr redraw_game
        ldx #6
-       txa
        pha
        jsr delay_250ms
        pla
        tax
        dex
        bne -
        rts

; Rendering is separate from the wait so the screen can be verified.
draw_result:
        jsr result_places
        lda #$93
        jsr text_out
        jsr text_plain

        ; How we did, in letters twice the size. On red if it was us.
        lda #2
        sta big_scale
        lda #1
        sta big_y
        lda #COL_WHITE*16+COL_GREEN
        sta big_ink
        lda WINNER_INDEX
        cmp zp_my_index
        bne .dr_not_last
        lda #COL_WHITE*16+COL_RED
        sta big_ink
        lda #5
        sta block_x
        lda #0
        sta block_y
        lda #30
        sta block_w
        lda #4
        sta block_h
        lda #COL_RED
        ldx #TILE_BLANK
        jsr fill_block
        lda #COL_RED
        jsr round_block
        lda #7
        bne .dr_came
.dr_not_last:
        ldx #0                  ; were we told where we came?
-       cpx result_known
        beq .dr_untold
        lda result_seats,x
        cmp zp_my_index
        beq .dr_told
        inx
        bne -
.dr_untold:
        lda #11
        sta big_x
        lda #<txt_game_over
        sta zp_ptr1
        lda #>txt_game_over
        sta zp_ptr1+1
        jsr big_text
        jmp .dr_list
.dr_told:
        lda #8
.dr_came:
        sta big_x
        lda #<txt_you_came
        sta zp_ptr1
        lda #>txt_you_came
        sta zp_ptr1+1
        jsr big_text
        ldx #0
-       lda result_seats,x
        cmp zp_my_index
        beq +
        inx
        bne -
+       jsr place_name
        jsr big_text

.dr_list:
        lda #0
        sta result_nth
.dr_player:
        ; Down one column of four, then another.
        ldx #11
        lda result_count
        cmp #5
        bcc +
        ldx #2
+       lda result_nth
        cmp #4
        bcc +
        ldx #21
+       stx result_x
        and #3
        asl
        asl
        adc #RESULT_ROW
        sta result_y

        ldx result_nth
        jsr place_name
        beq .dr_no_place
        lda result_nth
        clc
        adc #1
        cmp result_count
        bne +
        lda #COL_RED
        sta text_paper
+       ldx result_x
        ldy result_y
        iny
        jsr screen_print_at
        jsr text_plain
.dr_no_place:
        ldx result_nth
        ldy result_seats,x
        sty result_seat
        lda result_x
        clc
        adc #5
        tax
        lda SEAT_FACE,y
        ldy result_y
        jsr draw_face
        lda result_x
        clc
        adc #9
        tax
        ldy result_y
        iny
        jsr screen_goto
        ldx result_seat
        cpx zp_my_index
        bne .dr_them
        lda #COL_YELLOW
        jsr screen_set_color
        lda #<txt_you
        sta zp_ptr1
        lda #>txt_you
        sta zp_ptr1+1
        jsr screen_print
        jsr text_plain
        jmp .dr_next
.dr_them:
        jsr print_name
.dr_next:
        inc result_nth
        lda result_nth
        cmp result_count
        beq +
        jmp .dr_player
+
        ldx #1
        ldy #24
        lda #<txt_result_key
        sta zp_ptr1
        lda #>txt_result_key
        sta zp_ptr1+1
        jsr screen_print_at
        lda #0                  ; a key meant for the game must not skip this
        sta $c6
        rts

; Put everyone in order: those we were told about, then anyone we were not,
; then whoever finished last. result_known counts the first group.
result_places:
        ldy #0
        ldx #0
.rp_told:
        cpx FINISH_KNOWN
        beq .rp_rest
        lda FINISH_ORDER,x
        cmp WINNER_INDEX
        beq +
        sta result_seats,y
        iny
+       inx
        cpx #MAX_PLAYERS
        bne .rp_told
.rp_rest:
        sty result_known
        ldx #0
.rp_seat:
        lda SEAT_TAKEN,x
        beq .rp_next
        cpx WINNER_INDEX
        beq .rp_next
        sty result_count
        ldy #0
-       cpy result_known
        beq .rp_new
        txa
        cmp result_seats,y
        beq .rp_have
        iny
        bne -
.rp_new:
        ldy result_count
        txa
        sta result_seats,y
        iny
        bne .rp_next
.rp_have:
        ldy result_count
.rp_next:
        inx
        cpx #MAX_PLAYERS
        bne .rp_seat
        lda WINNER_INDEX
        and #7
        sta result_seats,y
        iny
        sty result_count
        rts

; X = position -> zp_ptr1 = "1ST" and so on, or "LAST". Z set if we were never
; told.
place_name:
        inx
        cpx result_count
        beq .nm_last
        dex
        cpx result_known
        bcs .nm_untold
        txa
        asl
        asl
        adc #<txt_places
        sta zp_ptr1
        lda #>txt_places
        adc #0
        sta zp_ptr1+1
        rts                     ; never page zero, so Z is clear
.nm_last:
        lda #<txt_last
        sta zp_ptr1
        lda #>txt_last
        sta zp_ptr1+1
        rts
.nm_untold:
        lda #0
        rts

result_seats: !fill MAX_PLAYERS+1, 0
result_known: !byte 0
result_count: !byte 0
result_nth: !byte 0
result_seat: !byte 0
result_x: !byte 0
result_y: !byte 0

txt_places:
        !text "1ST"
        !byte 0
        !text "2ND"
        !byte 0
        !text "3RD"
        !byte 0
        !text "4TH"
        !byte 0
        !text "5TH"
        !byte 0
        !text "6TH"
        !byte 0
        !text "7TH"
        !byte 0
txt_last:
        !text "LAST"
        !byte 0
txt_you:
        !text "YOU"
        !byte 0
txt_you_came:
        !text "YOU CAME "
        !byte 0
txt_game_over:
        !text "GAME OVER"
        !byte 0
txt_result_key:
        !text "PRESS A KEY FOR THE MENU"
        !byte 0
