; =============================================================================
; TABLE MODULE
; =============================================================================
; The card table, as a 320x200 picture in the VIC's fourth 16K.
;
; Every 8x8 cell has an ink and a paper of its own. The picture's bits live in
; the RAM under the KERNAL and its colours at $CC00. Writing under the ROM needs
; no banking, so nothing here ever reads the picture back.
;
; Words still go through the KERNAL. text_out hands each character over, then
; draws the same cell in the picture, so $0400 keeps a hidden copy of whatever
; the table says. The display tests read it there.

TABLE_BITS      = $e000
TABLE_COLOURS   = $cc00
TABLE_FONT      = $ca00         ; 64 characters copied from ROM

FELT            = COL_BLACK*16+COL_GREEN
FELT_ON_CARD    = COL_GREEN*16  ; ink for a corner, over the card's own paper
BAR_ROW         = 23            ; rows 23 and 24 are the black bar

TILE_BLANK      = 0
TILE_SHADOW     = 1
TILE_TL         = 2
TILE_TR         = 3
TILE_BL         = 4
TILE_BR         = 5
TILE_LAP        = 6
TILE_TOP        = 7

gfx_src         = $24           ; $24-$25 - eight bytes to draw
gfx_bits        = $26           ; $26-$27 - the cell's bits
gfx_colours     = $28           ; $28-$29 - the cell's colours
gfx_ink         = $2a           ; ink*16 + paper
gfx_shift       = $2b

; -----------------------------------------------------------------------------
; Clear the picture and show it.
; -----------------------------------------------------------------------------
table_init:
        lda font_ready
        bne .ti_clear
        ; Once only, before any connection: the ROM hides the I/O chips, and a
        ; modem byte arriving meanwhile would be lost.
        php
        sei
        lda $01
        pha
        and #$fb
        sta $01
        ldx #0
-       lda $d000,x
        sta TABLE_FONT,x
        lda $d100,x
        sta TABLE_FONT+$100,x
        inx
        bne -
        pla
        sta $01
        plp
        inc font_ready
.ti_clear:
        jsr table_clear
        lda #COL_BLACK
        sta $d020
        lda $dd00               ; the modem's lines share this port
        and #$fc
        sta $dd00
        lda #$38                ; colours at $CC00, bits at $E000
        sta $d018
        lda #$3b
        sta $d011
        rts

font_ready:
        !byte 0

table_clear:
        lda #COL_GREEN
        sta text_paper
        lda #>TABLE_BITS
        sta gfx_bits+1
        lda #0
        sta gfx_bits
        tay
-       sta (gfx_bits),y
        iny
        bne -
        inc gfx_bits+1          ; the picture runs to the top of memory
        bne -
        ldx #0
        lda #FELT
-       sta TABLE_COLOURS,x
        sta TABLE_COLOURS+$100,x
        sta TABLE_COLOURS+$200,x
        sta TABLE_COLOURS+$298,x        ; stops at the bar
        inx
        bne -
        lda #COL_WHITE*16
        ldx #79
-       sta TABLE_COLOURS+BAR_ROW*40,x
        dex
        bpl -
        rts

; -----------------------------------------------------------------------------
; Print one character, as CHROUT does. Preserves A, X and Y.
; -----------------------------------------------------------------------------
text_paper:
        !byte COL_GREEN
.to_a:  !byte 0
.to_x:  !byte 0
.to_y:  !byte 0
.to_row: !byte 0
.to_col: !byte 0

text_out:
        sta .to_a
        stx .to_x
        sty .to_y
        cmp #$93
        beq .to_wipe
        and #$7f
        cmp #' '
        bcc .to_control
        lda $d1                 ; the KERNAL's line pointer, before it moves on
        sta gfx_src
        lda $d2
        sta gfx_src+1
        lda $d3
        sta .to_col
        lda $d6
        sta .to_row
        lda .to_a
        jsr CHROUT
        ldy .to_col
        lda (gfx_src),y
        jsr text_cell
        jmp .to_done
.to_wipe:
        jsr CHROUT
        jsr table_clear
        jmp .to_done
.to_control:
        lda .to_a
        jsr CHROUT
.to_done:
        ldx .to_x
        ldy .to_y
        lda .to_a
        rts

; A = screen code, for the cell at .to_col, .to_row
text_cell:
        pha
        lda #0
        sta gfx_src+1
        pla
        cmp #$80
        ror gfx_shift           ; bit 7 = reversed
        and #$7f
        cmp #64
        bcc .tc_known
        lda #' '                ; only the first 64 characters are kept
.tc_known:
        asl
        asl
        rol gfx_src+1
        asl
        rol gfx_src+1
        clc
        adc #<TABLE_FONT
        sta gfx_src
        lda gfx_src+1
        adc #>TABLE_FONT
        sta gfx_src+1
        bit gfx_shift
        bpl .tc_plain
        ldy #7
-       lda (gfx_src),y
        eor #$ff
        sta cell_work,y
        dey
        bpl -
        lda #<cell_work
        sta gfx_src
        lda #>cell_work
        sta gfx_src+1
.tc_plain:
        ldx .to_col
        ldy .to_row
        jsr cell_at
        ldx text_paper
        lda .to_row
        cmp #BAR_ROW
        bcc .tc_table
        ldx #COL_BLACK
.tc_table:
        stx gfx_ink
        lda $0286
        asl
        asl
        asl
        asl
        ora gfx_ink
        sta gfx_ink
        jmp put_cell

cell_work:
        !fill 8, 0

; -----------------------------------------------------------------------------
; X = column, Y = row -> point at that cell. Preserves X and Y.
; -----------------------------------------------------------------------------
cell_at:
        txa
        clc
        adc colour_rows_lo,y
        sta gfx_colours
        lda colour_rows_hi,y
        adc #0
        sta gfx_colours+1
        lda #0
        sta gfx_bits+1
        txa
        asl
        asl
        asl
        rol gfx_bits+1
        clc
        adc bit_rows_lo,y
        sta gfx_bits
        lda gfx_bits+1
        adc bit_rows_hi,y
        sta gfx_bits+1
        rts

; TABLE_COLOURS + row*40 and TABLE_BITS + row*320
colour_rows_lo:
        !byte $00, $28, $50, $78, $a0, $c8, $f0, $18
        !byte $40, $68, $90, $b8, $e0, $08, $30, $58
        !byte $80, $a8, $d0, $f8, $20, $48, $70, $98
        !byte $c0
colour_rows_hi:
        !byte $cc, $cc, $cc, $cc, $cc, $cc, $cc, $cd
        !byte $cd, $cd, $cd, $cd, $cd, $ce, $ce, $ce
        !byte $ce, $ce, $ce, $ce, $cf, $cf, $cf, $cf
        !byte $cf
bit_rows_lo:
        !byte $00, $40, $80, $c0, $00, $40, $80, $c0
        !byte $00, $40, $80, $c0, $00, $40, $80, $c0
        !byte $00, $40, $80, $c0, $00, $40, $80, $c0
        !byte $00
bit_rows_hi:
        !byte $e0, $e1, $e2, $e3, $e5, $e6, $e7, $e8
        !byte $ea, $eb, $ec, $ed, $ef, $f0, $f1, $f2
        !byte $f4, $f5, $f6, $f7, $f9, $fa, $fb, $fc
        !byte $fe

; -----------------------------------------------------------------------------
; Draw a cell and move to the one below it. Preserves X.
; put_tile: X = tile, A = ink*16 + paper.  put_cell: gfx_src and gfx_ink.
; -----------------------------------------------------------------------------
put_felt:
        lda #FELT
        ldx #TILE_BLANK
put_tile:
        sta gfx_ink
        txa
        asl
        asl
        asl
        clc
        adc #<tiles
        sta gfx_src
        lda #>tiles
        adc #0
        sta gfx_src+1
put_cell:
        ldy #7
-       lda (gfx_src),y
        sta (gfx_bits),y
        dey
        bpl -
        iny
        lda gfx_ink
        sta (gfx_colours),y
        clc
        lda gfx_bits
        adc #<320
        sta gfx_bits
        lda gfx_bits+1
        adc #>320
        sta gfx_bits+1
        clc
        lda gfx_colours
        adc #40
        sta gfx_colours
        bcc +
        inc gfx_colours+1
+       rts

; Fill a block with one tile. Set block_x, _y, _w, _h; X = tile, A = colours.
; Leaves block_x and block_y alone.
fill_block:
        stx .fb_tile
        sta .fb_ink
        ldx block_w
        stx .fb_left
        ldx block_x
.fb_column:
        ldy block_y
        jsr cell_at
        stx .fb_x
        lda block_h
        sta .fb_down
-       lda .fb_ink
        ldx .fb_tile
        jsr put_tile
        dec .fb_down
        bne -
        ldx .fb_x
        inx
        dec .fb_left
        bne .fb_column
        rts
block_x: !byte 0
block_y: !byte 0
block_w: !byte 0
block_h: !byte 0
.fb_tile: !byte 0
.fb_ink: !byte 0
.fb_left: !byte 0
.fb_down: !byte 0
.fb_x:  !byte 0

; Round the four corners of that block. A = the block's paper.
round_block:
        ora #FELT_ON_CARD
        sta .fb_ink
        ldx block_x
        ldy block_y
        jsr cell_at
        lda .fb_ink
        ldx #TILE_TL
        jsr put_tile
        jsr .rb_bottom
        ldx block_x
        jsr cell_at
        lda .fb_ink
        ldx #TILE_BL
        jsr put_tile
        jsr .rb_right
        ldy block_y
        jsr cell_at
        lda .fb_ink
        ldx #TILE_TR
        jsr put_tile
        jsr .rb_bottom
        jsr .rb_right
        jsr cell_at
        lda .fb_ink
        ldx #TILE_BR
        jmp put_tile
.rb_bottom:
        lda block_y
        clc
        adc block_h
        tay
        dey
        rts
.rb_right:
        lda block_x
        clc
        adc block_w
        tax
        dex
        rts

; A shadow along the bottom of that block.
shadow_block:
        ldy block_y
        tya
        clc
        adc block_h
        tay
        ldx block_w
        stx .fb_left
        ldx block_x
-       jsr cell_at
        stx .fb_x
        sty .fb_down
        lda #FELT
        ldx #TILE_SHADOW
        jsr put_tile
        ldx .fb_x
        ldy .fb_down
        inx
        dec .fb_left
        bne -
        rts

; -----------------------------------------------------------------------------
; Work out a card's corner: A = card. Fills card_index with rank over suit, two
; cells wide, column by column, and sets card_ink and card_suit.
; -----------------------------------------------------------------------------
compose_card:
        pha
        lsr
        lsr
        lsr
        lsr
        lsr
        lsr
        sta card_suit
        cmp #2
        lda #COL_RED*16
        bcc .cc_ink
        lda #COL_BLACK*16
.cc_ink:
        sta card_ink
        pla
        and #$3f
        sec
        sbc #2
        cmp #13
        bcc .cc_rank
        ; No card yet: online, the table is drawn before the first state.
        lda #0
        ldx #31
-       sta card_index,x
        dex
        bpl -
        rts
.cc_rank:
        asl
        asl
        asl
        tax
        ldy #0
.cc_rank_row:
        lda #0
        sta gfx_shift
        lda rank_art,x
        lsr
        ror gfx_shift
        lsr
        ror gfx_shift
        lsr
        ror gfx_shift
        sta card_index,y
        lda gfx_shift
        sta card_index+16,y
        inx
        iny
        cpy #8
        bne .cc_rank_row
        lda card_suit
        asl
        asl
        asl
        tax
.cc_suit_row:
        lda #0
        sta gfx_shift
        lda suit_art,x
        lsr
        ror gfx_shift
        lsr
        ror gfx_shift
        lsr
        ror gfx_shift
        lsr
        ror gfx_shift
        sta card_index,y
        lda gfx_shift
        sta card_index+16,y
        inx
        iny
        cpy #16
        bne .cc_suit_row
        rts

; Turn card_index upside down, for the opposite corner of a whole card.
turn_index:
        ldx #0
        ldy #31
.tn_pair:
        lda card_index,x
        jsr .tn_mirror
        pha
        lda card_index,y
        jsr .tn_mirror
        sta card_index,x
        pla
        sta card_index,y
        inx
        dey
        cpx #16
        bne .tn_pair
        rts
.tn_mirror:
        sta gfx_src
        lda #1
        sta gfx_shift
-       lsr gfx_src
        rol gfx_shift
        bcc -
        lda gfx_shift
        rts

card_index: !fill 32, 0
card_ink:  !byte 0
card_suit: !byte 0
card_paper: !byte 0

; Draw two cells by two from card_index or the suit's large pip.
; X = column, Y = row. Uses card_ink and card_paper.
put_index:
        lda #<card_index
        sta .pq_from
        lda #>card_index
        sta .pq_from+1
        bne .pq_go
put_pip:
        lda card_suit
        asl
        asl
        asl
        asl
        asl
        clc
        adc #<pip_art
        sta .pq_from
        lda #>pip_art
        adc #0
        sta .pq_from+1
.pq_go:
        lda card_ink
        ora card_paper
        sta gfx_ink
        jsr .pq_column
        inx
.pq_column:
        jsr cell_at
        sty .pq_row
        jsr .pq_cell
        jsr .pq_cell
        ldy .pq_row
        rts
.pq_cell:
        lda .pq_from
        sta gfx_src
        lda .pq_from+1
        sta gfx_src+1
        clc
        lda .pq_from
        adc #8
        sta .pq_from
        bcc +
        inc .pq_from+1
+       jmp put_cell
.pq_from: !byte 0, 0
.pq_row: !byte 0

        !source "src/card_art.asm"
