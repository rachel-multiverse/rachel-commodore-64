; =============================================================================
; TITLE MODULE
; =============================================================================
; The first thing anyone sees: the name dealt out as six cards, the cast lined
; up like a school photo, and the two ways to play.

MENU_ROW        = 19            ; three rows, and their shadow

draw_title:
        ldx #0
.dt_card:
        stx title_nth
        txa
        lsr
        lda #1                  ; every other card sits a row lower
        adc #0
        sta block_y
        lda title_columns,x
        sta block_x
        lda #5
        sta block_w
        lda #7
        sta block_h
        jsr white_card
        ldx title_nth
        lda title_inks,x
        sta gfx_ink
        sta big_ink
        lda title_suits,x       ; a small suit under the letter
        asl
        asl
        asl
        clc
        adc #<suit_art
        sta gfx_src
        lda #>suit_art
        adc #0
        sta gfx_src+1
        lda block_y
        clc
        adc #5
        tay
        ldx block_x
        inx
        inx
        jsr cell_at
        jsr put_cell
        lda #3
        sta big_scale
        ldy block_y
        iny
        ldx block_x
        inx
        stx big_x
        sty big_y
        ldx title_nth
        lda txt_rachel,x
        jsr big_letter
        ldx title_nth
        inx
        cpx #6
        bne .dt_card

        ldx #6
        ldy #10
        lda #<txt_tagline
        sta zp_ptr1
        lda #>txt_tagline
        sta zp_ptr1+1
        jsr screen_print_at

        ; Two rows of seven, the back row standing between those in front.
        lda #0
        sta title_nth
.dt_face:
        lda title_nth
        ldy #11
        ldx #2
        cmp #7
        bcc +
        sbc #7
        ldy #14
        ldx #5
+       sta title_offset
        asl
        asl
        adc title_offset
        stx title_offset
        adc title_offset
        tax
        lda title_nth
        clc
        adc #FACE_CAST
        jsr draw_face
        inc title_nth
        lda title_nth
        cmp #CAST_SIZE
        bne .dt_face

        ldx #3
        ldy #<txt_solo_game
        lda #>txt_solo_game
        jsr menu_card
        ldx #21
        ldy #<txt_online
        lda #>txt_online
        jsr menu_card
        ldx #1
        ldy #BAR_ROW
        lda #<txt_title
        sta zp_ptr1
        lda #>txt_title
        sta zp_ptr1+1
        jmp screen_print_at

title_nth: !byte 0
title_offset: !byte 0
title_columns: !byte 2, 8, 14, 20, 26, 32
title_suits: !byte SUIT_HEARTS, SUIT_SPADES, SUIT_DIAMONDS
        !byte SUIT_CLUBS, SUIT_HEARTS, SUIT_SPADES
title_inks: !byte COL_RED*16+COL_WHITE, COL_BLACK*16+COL_WHITE
        !byte COL_RED*16+COL_WHITE, COL_BLACK*16+COL_WHITE
        !byte COL_RED*16+COL_WHITE, COL_BLACK*16+COL_WHITE
txt_rachel: !text "RACHEL"
txt_tagline:
        !text "LAST ONE HOLDING CARDS LOSES"
        !byte 0
txt_title:
        !text "RACHEL V1.0"
        !byte 0
txt_solo_game:
        !text "S SOLO GAME"
        !byte 0
txt_online:
        !text "O PLAY ONLINE"
        !byte 0

; A white card with a shadow, in the current block.
white_card:
        lda #COL_WHITE
        ldx #TILE_BLANK
        jsr fill_block
        lda #COL_WHITE
        jsr round_block
        jmp shadow_block

; X = column, A/Y = words, starting with the key to press.
menu_card:
        sty zp_ptr1
        sta zp_ptr1+1
        stx block_x
        lda #MENU_ROW
        sta block_y
        lda #16
        sta block_w
        lda #3
        sta block_h
        jsr white_card
        lda #COL_WHITE
        sta text_paper
        lda #COL_RED
        jsr screen_set_color
        ldx block_x
        inx
        ldy #MENU_ROW+1
        jsr screen_goto
        ldy #0
-       lda (zp_ptr1),y
        beq +
        jsr text_out
        lda #COL_BLACK          ; only the key is red
        jsr screen_set_color
        iny
        bne -
+       ; and carry on, to put the colours back

; White words on the table again.
text_plain:
        lda #COL_GREEN
        sta text_paper
        lda #COL_WHITE
        jmp screen_set_color

; Take the menu away, and leave its space for a question.
menu_clear:
        lda #0
        sta block_x
        lda #MENU_ROW-1
        sta block_y
        lda #40
        sta block_w
        lda #5
        sta block_h
        lda #FELT
        ldx #TILE_BLANK
        jmp fill_block

; -----------------------------------------------------------------------------
; Letters two or three times their size, one after another.
; Set big_scale, big_ink, big_x and big_y. big_x moves along.
; -----------------------------------------------------------------------------
big_text:
        ldy #0
.bt_letter:
        sty .bt_at
        lda (zp_ptr1),y
        beq .bt_done
        jsr big_letter
        ldy .bt_at
        iny
        bne .bt_letter
.bt_done:
        rts
.bt_at: !byte 0

big_letter:                     ; A = PETSCII
        and #$3f
        ldx #0
        stx big_from+1
        asl
        asl
        rol big_from+1
        asl
        rol big_from+1
        clc
        adc #<TABLE_FONT
        sta big_from
        lda big_from+1
        adc #>TABLE_FONT
        sta big_from+1
        ldx big_scale
        lda big_first-2,x
        sta big_index
        stx big_columns
.bl_column:
        ldx big_x
        ldy big_y
        jsr cell_at
        inc big_x
        lda #0
        sta big_row
        lda big_scale
        sta big_repeat
        sta big_cells
.bl_cell:
        lda #0
        sta big_line
        lda big_from
        sta gfx_src
        lda big_from+1
        sta gfx_src+1
.bl_line:
        ldy big_row
        lda (gfx_src),y
        sta gfx_shift
        ldx big_index
        ldy big_starts,x
        beq +
-       asl gfx_shift
        dey
        bne -
+       lda big_phases,x
        sta big_phase
        ldy #8
.bl_dot:
        lda gfx_shift
        asl
        rol big_out
        inc big_phase
        lda big_phase
        cmp big_scale
        bne +
        lda #0
        sta big_phase
        asl gfx_shift
+       dey
        bne .bl_dot
        ldx big_line
        lda big_out
        sta cell_work,x
        dec big_repeat
        bne +
        inc big_row
        lda big_scale
        sta big_repeat
+       inc big_line
        lda big_line
        cmp #8
        bne .bl_line
        lda #<cell_work
        sta gfx_src
        lda #>cell_work
        sta gfx_src+1
        lda big_ink
        sta gfx_ink
        jsr put_cell
        dec big_cells
        bne .bl_cell
        inc big_index
        dec big_columns
        beq +
        jmp .bl_column
+       rts

; Where in a letter's row each column starts, and how far into that dot:
; two columns at twice the size, then three at three times.
big_first:  !byte 0, 2
big_starts: !byte 0, 4, 0, 2, 5
big_phases: !byte 0, 0, 0, 2, 1
big_scale:  !byte 0
big_ink:    !byte 0
big_x:      !byte 0
big_y:      !byte 0
big_from:   !byte 0, 0
big_index:  !byte 0
big_columns: !byte 0
big_cells:  !byte 0
big_row:    !byte 0
big_line:   !byte 0
big_repeat: !byte 0
big_phase:  !byte 0
big_out:    !byte 0
