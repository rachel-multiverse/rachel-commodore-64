; =============================================================================
; PLAYERS MODULE
; =============================================================================
; The people around the table: a face, a name and how many cards they hold.
; They sit across rows 1-4 in the order they play, starting after us.

        !source "src/face_art.asm"

FACE_PLAYER     = 0             ; anyone we have no picture for
FACE_CAST       = 1             ; the first of the cast
CAST_SIZE       = FACE_COUNT-FACE_CAST
FACE_Y          = 1
NAME_SHOWN      = 9             ; letters that fit under a face

; -----------------------------------------------------------------------------
; Sit a different set of the cast down for a solo game.
; -----------------------------------------------------------------------------
players_cast:
        lda SK_RANDOM_SEED+2    ; the clock, the raster and a free timer
        eor SK_RANDOM_SEED+3
        eor SK_RANDOM_SEED+4
-       cmp #CAST_SIZE
        bcc +
        sbc #CAST_SIZE
        bcs -
+       tay
        ldx #1
.pc_seat:
        ; Steps of five visit all fourteen before repeating anyone.
        tya
        clc
        adc #5
        cmp #CAST_SIZE
        bcc +
        sbc #CAST_SIZE
+       tay
        clc
        adc #FACE_CAST
        sta SEAT_FACE,x
        asl
        asl
        asl
        sta .pc_from
        txa
        pha
        tya
        pha
        jsr name_slot
        ldx .pc_from
        ldy #0
-       lda face_names,x
        sta (zp_ptr1),y
        inx
        iny
        cpy #8
        bne -
        lda #0
        sta (zp_ptr1),y
        pla
        tay
        pla
        tax
        inx
        cpx #MAX_PLAYERS
        bne .pc_seat
        rts
.pc_from: !byte 0

; X = seat -> zp_ptr1 = that seat's name. Preserves X and Y.
name_slot:
        txa
        asl
        asl
        asl
        asl
        clc
        adc #<PLAYER_NAMES
        sta zp_ptr1
        lda #>PLAYER_NAMES
        adc #0
        sta zp_ptr1+1
        rts

; -----------------------------------------------------------------------------
; Keep a name the host has sent. One of the cast is known by name, because a
; host may sit them at an online table too.
; -----------------------------------------------------------------------------
rubp_parse_player_name:
        ldx SERIAL_RX_BUF+PAYLOAD_START
        cpx #MAX_PLAYERS
        bcs .pn_done
        jsr name_slot
        stx .pn_seat

        ldx #0                  ; "The Scribe" signs as "Scribe"
-       lda SERIAL_RX_BUF+PAYLOAD_START+1,x
        jsr upper_case
        cmp txt_the,x
        bne .pn_no_the
        inx
        cpx #4
        bne -
        beq .pn_copy
.pn_no_the:
        ldx #0
.pn_copy:
        ldy #0
.pn_letter:
        lda SERIAL_RX_BUF+PAYLOAD_START+1,x
        jsr upper_case
        sta (zp_ptr1),y
        beq .pn_ended
        inx
        iny
        cpy #NAME_LENGTH-1
        bne .pn_letter
        lda #0
        sta (zp_ptr1),y
.pn_ended:
        ldx #FACE_CAST
.pn_face:
        txa
        asl
        asl
        asl
        sta .pn_from
        stx .pn_try
        ldy #0
.pn_match:
        ldx .pn_from
        lda face_names,x
        cmp (zp_ptr1),y
        bne .pn_next
        cmp #0
        beq .pn_known
        inc .pn_from
        iny
        cpy #8
        bne .pn_match
        lda (zp_ptr1),y         ; eight letters matched: is there a ninth?
        beq .pn_known
.pn_next:
        ldx .pn_try
        inx
        cpx #FACE_COUNT
        bne .pn_face
        ldx #FACE_PLAYER
        stx .pn_try
.pn_known:
        lda .pn_try
        ldx .pn_seat
        sta SEAT_FACE,x
.pn_done:
        rts
.pn_seat: !byte 0
.pn_from: !byte 0
.pn_try: !byte 0
txt_the: !byte $54, $48, $45, $20

; A = ASCII letter -> A = capital. Preserves X and Y.
upper_case:
        cmp #$61
        bcc +
        cmp #$7b
        bcs +
        and #$df
+       rts

; -----------------------------------------------------------------------------
; Draw everyone else at the table
; -----------------------------------------------------------------------------
draw_players:
        ; A seat that has ever held cards is taken, even once it is out.
        ldx #MAX_PLAYERS-1
        ldy #0
.dp_count:
        lda PLAYER_COUNTS,x
        beq +
        lda #1
        sta SEAT_TAKEN,x
+       cpx zp_my_index
        beq +
        lda SEAT_TAKEN,x
        beq +
        iny
+       dex
        bpl .dp_count
        cpy players_shown
        beq .dp_same
        sty players_shown       ; everyone moves up: clear the row
        lda #0
        sta block_x
        lda #FACE_Y
        sta block_y
        lda #40
        sta block_w
        lda #4
        sta block_h
        lda #FELT
        ldx #TILE_BLANK
        jsr fill_block
.dp_same:
        lda players_shown
        bne +
        rts
+       ; Six columns each, centred; seven players sit half a column closer.
        ldx #1
        cmp #7
        bcs .dp_left
        ; (40 - (6n - 1)) / 2 = 20 - 3n
        asl
        adc players_shown
        eor #$ff
        sec
        adc #20
        tax
.dp_left:
        stx player_x
        lda #0
        sta .dp_nth
        lda zp_my_index
        sta player_seat
.dp_seat:
        lda player_seat
        clc
        adc #1
        and #7
        sta player_seat
        cmp zp_my_index
        beq .dp_done
        tax
        lda SEAT_TAKEN,x
        beq .dp_seat
        jsr draw_player
        lda player_x
        clc
        adc #6
        sta player_x
        lda players_shown
        cmp #7
        bne .dp_seat
        lda .dp_nth
        eor #1
        sta .dp_nth
        beq .dp_seat
        dec player_x            ; five columns, then six
        jmp .dp_seat
.dp_done:
        rts
.dp_nth: !byte 0

players_shown: !byte 0
player_seat: !byte 0
player_x: !byte 0

draw_player:
        lda SEAT_FACE,x
        ldx player_x
        ldy #FACE_Y
        jsr draw_face

        ; How many cards they hold, on a card of its own.
        jsr small_clear
        ldx player_seat
        lda PLAYER_COUNTS,x
        beq .dc_out
        ldx #0
-       cmp #10
        bcc +
        sbc #10
        inx
        bcs -
+       sta .dc_units
        txa
        beq .dc_single
        clc
        adc #'0'
        ldx #0
        jsr small_letter
        lda .dc_units
        clc
        adc #'0'
        ldx #4
        jsr small_letter
        jmp .dc_card
.dc_single:
        ; One digit has room to be read across the room.
        lda .dc_units
        clc
        adc #'0'
        asl
        asl
        asl                     ; the digits are at $180 in the font
        tax
        ldy #0
-       lda TABLE_FONT+$100,x
        sta small_work,y
        inx
        iny
        cpy #8
        bne -
.dc_card:
        lda #1
        ldx #COL_BLACK*16+COL_WHITE
        jsr .dc_put
        lda #FELT
        ldx #TILE_SHADOW
        jsr put_tile
        jmp .dc_name
.dc_out:
        lda #'O'
        ldx #1
        jsr small_letter
        lda #'U'
        ldx #5
        jsr small_letter
        lda #'T'
        ldx #9
        jsr small_letter
        lda #2
        ldx #COL_WHITE*16+COL_GREEN
        jsr .dc_put
        ldx player_x            ; the card has gone, and so has its shadow
        inx
        inx
        inx
        ldy #FACE_Y+2
        jsr cell_at
        jsr put_felt

.dc_name:
        jsr small_clear
        ldx player_seat
        jsr name_slot
        ldy #0
-       lda (zp_ptr1),y
        beq +
        iny
        cpy #NAME_SHOWN
        bne -
+       tya
        bne .dc_named
        ; The host has not said who they are.
        lda #'P'
        ldx #12
        jsr small_letter
        lda player_seat
        clc
        adc #'1'
        ldx #16
        jsr small_letter
        jmp .dc_name_put
.dc_named:
        ; Centre it under the face and the card: (33 - 4 * letters) / 2
        asl
        eor #$ff
        sec
        adc #16
        bpl +
        lda #0
+       tax
        ldy #0
.dc_letter:
        lda (zp_ptr1),y
        beq .dc_name_put
        jsr small_letter
        txa
        clc
        adc #4
        tax
        iny
        cpy #NAME_SHOWN
        bne .dc_letter
.dc_name_put:
        lda #COL_WHITE*16+COL_GREEN
        sta gfx_ink
        lda #5
        ldx player_x
        ldy #FACE_Y+3
        jsr small_put
        ; Red for whoever sent the stack that is waiting, yellow for whose turn
        ; it is. No wider than the face and the card unless the name is.
        ldx #COL_WHITE*16+COL_RED
        lda player_seat
        cmp ATTACKER
        beq +
        ldx #COL_BLACK*16+COL_YELLOW
        cmp zp_current_turn
        beq +
        rts
+       stx gfx_ink
        ldx player_seat
        jsr name_slot
        ldy #0
-       lda (zp_ptr1),y
        beq +
        iny
        cpy #NAME_SHOWN
        bne -
        lda #5
        bne .dc_lit
+       lda #4
.dc_lit:
        ldx player_x
        ldy #FACE_Y+3
        jmp small_put
.dc_put:
        stx gfx_ink
        ldx player_x
        inx
        inx
        inx
        ldy #FACE_Y+1
        jmp small_put
.dc_units: !byte 0

; A = face, X = column, Y = row
draw_face:
        sty .fc_row
        tay
        lda face_colours,y
        sta .fc_ink
        lda face_art_lo,y
        sta .fc_from
        lda face_art_hi,y
        sta .fc_from+1
        lda #3
        sta .fc_columns
.fc_column:
        ldy .fc_row
        jsr cell_at
        lda #3
        sta .fc_cells
.fc_cell:
        lda .fc_from
        sta gfx_src
        lda .fc_from+1
        sta gfx_src+1
        lda .fc_ink
        sta gfx_ink
        jsr put_cell
        lda .fc_from
        clc
        adc #8
        sta .fc_from
        bcc +
        inc .fc_from+1
+       dec .fc_cells
        bne .fc_cell
        inx
        dec .fc_columns
        bne .fc_column
        rts
.fc_row: !byte 0
.fc_ink: !byte 0
.fc_from: !byte 0, 0
.fc_columns: !byte 0
.fc_cells: !byte 0

; X = seat. Print their name, up to nine letters. A name comes from the host, so
; anything the screen could take for a command is left out.
print_name:
        jsr name_slot
        ldy #0
        lda (zp_ptr1),y
        beq .pr_nameless
.pr_letter:
        cmp #$20
        bcc .pr_odd
        cmp #$5b
        bcc .pr_print
.pr_odd:
        lda #'-'
.pr_print:
        jsr text_out
        iny
        cpy #NAME_SHOWN
        beq .pr_done
        lda (zp_ptr1),y
        bne .pr_letter
.pr_done:
        rts
.pr_nameless:
        txa
        pha
        lda #<txt_player
        sta zp_ptr1
        lda #>txt_player
        sta zp_ptr1+1
        jsr screen_print
        pla
        clc
        adc #'1'
        jmp text_out
txt_player:
        !text "PLAYER "
        !byte 0

; -----------------------------------------------------------------------------
; Small lettering, four dots to a letter. Clear small_work, add letters at a
; dot offset, then put the cells across the screen.
; -----------------------------------------------------------------------------
small_clear:
        lda #0
        ldx #47
-       sta small_work,x
        dex
        bpl -
        rts

; A = letter, X = dot. Anything but a letter or a digit is a gap.
; Preserves X and Y.
small_letter:
        stx .sl_x
        sty .sl_y
        cmp #'0'
        bcc .sl_done
        cmp #'9'+1
        bcs .sl_not_digit
        sbc #'0'-26-1           ; carry is clear: digits follow the letters
        jmp .sl_known
.sl_not_digit:
        cmp #'A'
        bcc .sl_done
        cmp #'Z'+1
        bcs .sl_done
        sbc #'A'-1
.sl_known:
        sta .sl_left            ; five rows each
        asl
        asl
        adc .sl_left
        tay
        txa
        and #7
        sta .sl_shift
        txa
        and #$f8
        ora #2                  ; two dots down
        tax
        lda #5
        sta .sl_left
.sl_row:
        lda #0
        sta gfx_shift
        lda small_letters,y
        sty .sl_glyph
        ldy .sl_shift
        beq +
-       lsr
        ror gfx_shift
        dey
        bne -
+       ora small_work,x
        sta small_work,x
        lda gfx_shift
        ora small_work+8,x
        sta small_work+8,x
        inx
        ldy .sl_glyph
        iny
        dec .sl_left
        bne .sl_row
.sl_done:
        ldx .sl_x
        ldy .sl_y
        rts
.sl_x:  !byte 0
.sl_y:  !byte 0
.sl_left: !byte 0
.sl_shift: !byte 0
.sl_glyph: !byte 0

; A = cells, X = column, Y = row, gfx_ink set. Leaves the pointer below the
; last cell.
small_put:
        sta .sp_left
        sty .sp_row
        lda #<small_work
        sta gfx_src
        lda #>small_work
        sta gfx_src+1
.sp_cell:
        ldy .sp_row
        jsr cell_at
        jsr put_cell
        lda gfx_src
        clc
        adc #8
        sta gfx_src
        bcc +
        inc gfx_src+1
+       inx
        dec .sp_left
        bne .sp_cell
        rts
.sp_left: !byte 0
.sp_row: !byte 0

small_work: !fill 48, 0
