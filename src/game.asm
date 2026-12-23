; =============================================================================
; GAME MODULE
; =============================================================================
; Card display and game state rendering

; -----------------------------------------------------------------------------
; Card Encoding (from RUBP spec)
; -----------------------------------------------------------------------------
; Bits 7-6: Suit (00=Hearts, 01=Diamonds, 10=Clubs, 11=Spades)
; Bits 5-0: Rank (2-14, where 11=J, 12=Q, 13=K, 14=A)

; =============================================================================
; CARD DISPLAY
; =============================================================================
; The hand fills rows 15-22. The card under the cursor stands one row proud, and
; cards picked to play turn yellow.
;
; Up to 12 cards show three columns each and up to 17 show two. A bigger hand is
; dealt into two rows of small cards, 17 to a row, which holds all 32.

HAND_ROW        = 15
HAND_WIDE       = 12            ; most cards that can show three columns
HAND_ONE_ROW    = 17            ; most cards that fit in one row
CARD_WIDTH      = 5

; Move the cursor from hand_from, or mark the card under it. Redraws only the
; cards that touch the old place or the new one.
move_cursor:
        inc hand_partial
        jsr draw_hand
        dec hand_partial
        rts

; Z set if the card at card_number touches the cursor position in A.
.dh_touches:
        cmp #HAND_ONE_ROW
        bcc +
        sbc #HAND_ONE_ROW       ; the row in front lines up with the one behind
+       sta hand_near
        lda card_number
        sec
        sbc hand_near
        ldy hand_first
        beq .dt_reach
        clc                     ; behind a card is behind the two to its left
        adc #2
        cmp #5
        bcc .dt_yes
        bcs .dt_no
.dt_reach:
        cmp #3                  ; a card is up to three strides wide
        bcc .dt_yes
.dt_no:
        lda #1
        rts
.dt_yes:
        lda #0
        rts

draw_hand:
        lda #0
        sta hand_first
        lda #6
        sta hand_height
        lda #1
        sta hand_index_row
        lda #HAND_ROW
        sta hand_top
        ldx #3
        lda zp_hand_count
        sta hand_cards
        bne .dh_some
        jmp .dh_empty
.dh_some:
        cmp #HAND_WIDE+1
        bcc .dh_stride
        dex
        cmp #HAND_ONE_ROW+1
        bcc .dh_stride
        lda #3                  ; two rows of small cards
        sta hand_height
        lda #0
        sta hand_index_row
        lda #HAND_ONE_ROW
        sta hand_cards
.dh_stride:
        stx hand_stride
        ; Centre the row: 40 columns, less one stride a card and a whole card
        ; at the end.
        ldy hand_cards
        lda #0
        clc
-       dey
        beq +
        adc hand_stride
        bcc -                   ; never carries: the row is under 40 columns
+       adc #CARD_WIDTH
        sta hand_width
        lda #40
        sec
        sbc hand_width
        lsr
        sta hand_left

        lda hand_partial
        bne .dh_no_right
        ; Felt on both sides, in case the last hand was wider.
        lda #HAND_ROW
        sta block_y
        lda #8
        sta block_h
        lda #0
        sta block_x
        lda hand_left
        beq .dh_no_left
        sta block_w
        jsr .dh_felt
.dh_no_left:
        lda hand_left
        clc
        adc hand_width
        sta block_x
        lda #40
        sec
        sbc block_x
        beq .dh_no_right
        sta block_w
        jsr .dh_felt
.dh_no_right:
        jsr draw_card_row

        lda zp_hand_count
        sec
        sbc #HAND_ONE_ROW
        beq .dh_done
        bcc .dh_done
        sta hand_cards
        lda #HAND_ONE_ROW
        sta hand_first
        lda #HAND_ROW+3
        sta hand_top
        jmp draw_card_row
.dh_empty:
        lda #0
        sta block_x
        lda #HAND_ROW
        sta block_y
        lda #40
        sta block_w
        lda #8
        sta block_h
.dh_felt:
        lda #FELT
        ldx #TILE_BLANK
        jmp fill_block
.dh_done:
        rts

; One row of overlapping cards.
draw_card_row:
        lda #0
        sta card_number
        lda hand_left
        sta card_column
.cr_card:
        lda hand_partial
        beq .cr_wanted
        lda zp_cursor_pos
        jsr .dh_touches
        beq .cr_wanted
        lda hand_from
        jsr .dh_touches
        beq .cr_wanted
        jmp .cr_next
.cr_wanted:
        lda card_number
        clc
        adc hand_first
        tax
        lda #1
        cpx zp_cursor_pos
        beq .cr_raised
        lda #0
.cr_raised:
        sta card_raised
        lda #COL_WHITE
        ldy SELECTED_CARDS,x
        beq .cr_paper
        lda #COL_YELLOW
.cr_paper:
        sta card_paper
        lda MY_HAND,x
        jsr compose_card
        lda hand_index_row
        bne .cr_composed
        jsr small_index
.cr_composed:
        ; Only the last card shows its whole face.
        ldy hand_stride
        ldx card_number
        inx
        cpx hand_cards
        php
        lda #0
        plp
        bne .cr_covered
        ldy #CARD_WIDTH
        lda #1
.cr_covered:
        sta card_last
        sty card_columns
        lda #0
        sta card_x
.cr_column:
        jsr draw_card_column
        inc card_x
        lda card_x
        cmp card_columns
        bne .cr_column
.cr_next:
        inc card_number
        lda card_number
        cmp hand_cards
        beq .cr_overlap
        lda card_column
        clc
        adc hand_stride
        sta card_column
        jmp .cr_card

        ; The raised card's top edge carries on behind the cards lying on it.
.cr_overlap:
        lda hand_first
        bne .cr_done            ; the front row stands against the back one
        lda zp_cursor_pos
        clc
        adc #1
        cmp hand_cards
        bcs .cr_done            ; the last card is already whole
        ldx zp_cursor_pos
        lda #COL_WHITE
        ldy SELECTED_CARDS,x
        beq .cr_overlap_paper
        lda #COL_YELLOW
.cr_overlap_paper:
        sta card_paper
        lda hand_left
        ldy zp_cursor_pos
        clc
-       dey
        bmi +
        adc hand_stride
        bcc -
+       sta card_column
        lda hand_stride
        sta card_x
.cr_top:
        lda card_column
        clc
        adc card_x
        tax
        ldy hand_top
        jsr cell_at
        lda hand_index_row
        beq .cr_top_small
        ldx #TILE_BLANK
        lda card_x
        cmp #CARD_WIDTH-1
        bne .cr_top_draw
        ldx #TILE_TR
        lda card_paper
        ora #FELT_ON_CARD
        bne .cr_top_put
.cr_top_small:
        ldx #TILE_TOP
.cr_top_draw:
        lda card_paper
.cr_top_put:
        jsr put_tile
        inc card_x
        lda card_x
        cmp #CARD_WIDTH
        bne .cr_top
.cr_done:
        rts

; A small card has no room above its rank, so a line marks its top edge.
small_index:
        ldx #6
-       lda card_index,x
        sta card_index+1,x
        lda card_index+16,x
        sta card_index+17,x
        dex
        bpl -
        lda #$ff
        sta card_index
        sta card_index+16
        rts

; Column card_x of the current card, from its top to the felt below.
draw_card_column:
        lda card_column
        clc
        adc card_x
        tax
        ldy hand_top
        lda card_raised
        bne .cc_top
        lda hand_first
        beq .cc_gap
        iny                     ; the back row shows above the front one
.cc_top:
        jsr cell_at
        jmp .cc_face
.cc_gap:
        jsr cell_at
        jsr put_felt
.cc_face:
        lda #0
        sta card_y
.cc_cell:
        jsr draw_card_cell
        inc card_y
        lda card_y
        cmp hand_height
        bne .cc_cell
        lda #FELT
        ldx #TILE_SHADOW
        jsr put_tile
        lda card_raised
        beq .cc_below
        jsr put_felt
.cc_below:
        lda hand_height
        cmp #6
        beq .cc_done
        lda hand_first
        bne .cc_done
        jsr put_felt            ; what the front row will cover, or not
        jsr put_felt
        jsr put_felt
.cc_done:
        rts

draw_card_cell:
        lda card_ink
        ora card_paper
        sta gfx_ink
        ; The rank and suit, in the two left columns.
        lda card_x
        cmp #2
        bcs .ce_not_index
        lda card_y
        sec
        sbc hand_index_row
        cmp #2
        bcs .ce_not_index
        asl
        asl
        asl
        ldx card_x
        beq +
        ora #16
+       tax
        ldy #0
-       lda card_index,x
        sta cell_work,y
        inx
        iny
        cpy #8
        bne -
        ; A card lying on another shows its left edge.
        lda card_x
        bne .ce_put_work
        lda card_number
        beq .ce_put_work
        ldy #7
-       lda cell_work,y
        ora #$80
        sta cell_work,y
        dey
        bpl -
.ce_put_work:
        lda #<cell_work
        sta gfx_src
        lda #>cell_work
        sta gfx_src+1
        jmp put_cell

.ce_not_index:
        lda hand_index_row
        beq .ce_small
        lda card_last
        beq .ce_edges
        ; The large pip, where there is a whole face to put it on.
        lda card_x
        cmp #2
        bcc .ce_edges
        cmp #4
        bcs .ce_edges
        lda card_y
        cmp #3
        bcc .ce_edges
        cmp #5
        bcs .ce_edges
        ; pip_art + suit*32 + column*16 + row*8
        lda card_suit
        asl
        asl
        ldx card_x
        cpx #3
        bcc +
        ora #2
+       ldx card_y
        cpx #4
        bcc +
        ora #1
+       asl
        asl
        asl
        clc
        adc #<pip_art
        sta gfx_src
        lda #>pip_art
        adc #0
        sta gfx_src+1
        jmp put_cell

.ce_small:
        lda card_y
        bne .ce_edges
        ldx #TILE_TOP
        bne .ce_put

.ce_edges:
        ldx #TILE_BLANK
        lda card_x
        bne .ce_not_left
        ldx #TILE_LAP
        lda card_number
        bne .ce_put
        ldx #TILE_BLANK
        lda hand_index_row
        beq .ce_put             ; small cards are square
        ldx #TILE_TL
        bne .ce_corner
.ce_not_left:
        cmp #CARD_WIDTH-1
        bne .ce_put
        lda hand_index_row
        beq .ce_put
        ldx #TILE_TR
.ce_corner:
        lda card_y
        beq .ce_round
        inx
        inx                     ; the matching bottom corner
        cmp #5
        beq .ce_round
        ldx #TILE_BLANK
.ce_put:
        lda gfx_ink
        jmp put_tile
.ce_round:
        lda card_paper
        ora #FELT_ON_CARD
        jmp put_tile

hand_partial:   !byte 0         ; set while only the cursor moves
hand_from:      !byte 0         ; where it was
hand_near:      !byte 0
hand_first:     !byte 0         ; index of this row's first card
hand_cards:     !byte 0         ; cards in this row
hand_stride:    !byte 0         ; columns between cards
hand_width:     !byte 0
hand_left:      !byte 0
hand_top:       !byte 0         ; where a raised card starts
hand_height:    !byte 0
hand_index_row: !byte 0         ; row of the rank: 1, or 0 on small cards
card_number:    !byte 0         ; position in this row
card_column:    !byte 0
card_columns:   !byte 0         ; how much of this card shows
card_raised:    !byte 0
card_last:      !byte 0
card_x:         !byte 0
card_y:         !byte 0

; -----------------------------------------------------------------------------
; Draw the top of the discard pile, whole, and any suit an ace has asked for
; -----------------------------------------------------------------------------
DISCARD_X       = 17
DISCARD_Y       = 5

draw_discard:
        lda #DISCARD_X
        sta block_x
        lda #DISCARD_Y
        sta block_y
        lda #6
        sta block_w
        lda #8
        sta block_h
        lda #COL_WHITE
        ldx #TILE_BLANK
        jsr fill_block
        lda #COL_WHITE
        sta card_paper
        jsr round_block
        jsr shadow_block
        lda DISCARD_TOP
        beq .dd_nominated       ; no card yet
        jsr compose_card
        ldx #DISCARD_X
        ldy #DISCARD_Y+1
        jsr put_index
        ldx #DISCARD_X+2
        ldy #DISCARD_Y+3
        jsr put_pip
        jsr turn_index
        ldx #DISCARD_X+4
        ldy #DISCARD_Y+5
        jsr put_index

.dd_nominated:
        lda #26
        sta block_x
        lda #9
        sta block_y
        lda #4
        sta block_w
        sta block_h
        lda NOMINATED_SUIT
        cmp #4
        bcs .dd_no_suit
        lda #COL_WHITE
        ldx #TILE_BLANK
        jsr fill_block
        lda #COL_WHITE
        jsr round_block
        jsr shadow_block
        ldx NOMINATED_SUIT
        stx card_suit
        lda #COL_RED*16
        cpx #2
        bcc .dd_ink
        lda #COL_BLACK*16
.dd_ink:
        sta card_ink
        ldx #27
        ldy #10
        jsr put_pip
        lda NOMINATED_SUIT
        asl
        tax
        lda suit_names,x
        sta zp_ptr1
        lda suit_names+1,x
        sta zp_ptr1+1
        ldx #31
        ldy #10
        jmp screen_print_at
.dd_no_suit:
        inc block_h             ; and its shadow
        lda #13                 ; and its name
        sta block_w
        lda #FELT
        ldx #TILE_BLANK
        jmp fill_block

; Padded, so a shorter name covers a longer one
suit_names:
        !word txt_hearts, txt_diamonds, txt_clubs, txt_spades

txt_hearts:   !text "HEARTS  "
              !byte 0
txt_diamonds: !text "DIAMONDS"
              !byte 0
txt_clubs:    !text "CLUBS   "
              !byte 0
txt_spades:   !text "SPADES  "
              !byte 0

; -----------------------------------------------------------------------------
; Print single digit (0-9)
; Input: A = number (0-99, only prints ones digit if >9)
; -----------------------------------------------------------------------------
print_digit:
        cmp #10
        bcc .single
        ; Two digits - print tens
        ldx #0
.tens:
        cmp #10
        bcc .print_tens
        sbc #10
        inx
        bne .tens
.print_tens:
        pha
        txa
        clc
        adc #'0'
        jsr text_out
        pla
.single:
        clc
        adc #'0'
        jsr text_out
        rts

; -----------------------------------------------------------------------------
; Draw the deck, how many are left in it, and any cards waiting to be picked up
; -----------------------------------------------------------------------------
DECK_X          = 9
DECK_Y          = 6
PANEL_X         = 26
PANEL_Y         = 6
PANEL_WIDTH     = 12

draw_game_info:
        lda #DECK_X
        sta block_x
        lda #DECK_Y
        sta block_y
        lda #CARD_WIDTH
        sta block_w
        lda DECK_COUNT
        bne .gi_deck
        lda #7                  ; an empty deck has no shadow either
        sta block_h
        lda #FELT
        ldx #TILE_BLANK
        jsr fill_block
        jmp .gi_count
.gi_deck:
        lda #6
        sta block_h
        jsr draw_deck
        jsr shadow_block
.gi_count:
        ldx #DECK_X
        ldy #13
        jsr screen_goto
        lda DECK_COUNT
        jsr print_digit
        lda #<txt_deck
        sta zp_ptr1
        lda #>txt_deck
        sta zp_ptr1+1
        jsr screen_print

        ; Red means someone has done this to you.
        lda #COL_GREEN
        ldx PENDING_DRAWS
        beq .gi_paper
        lda #COL_RED
.gi_paper:
        sta text_paper
        ldy #PANEL_Y
.gi_row:
        ldx #PANEL_X
        jsr screen_goto
        ldx #PANEL_WIDTH
        lda #' '
        jsr screen_repeat_char
        iny
        cpy #PANEL_Y+3
        bne .gi_row
        lda PENDING_DRAWS
        beq .gi_done
        ldx #PANEL_X+1
        ldy #PANEL_Y+1
        lda #<txt_pending
        sta zp_ptr1
        lda #>txt_pending
        sta zp_ptr1+1
        jsr screen_print_at
        lda PENDING_DRAWS
        jsr print_digit
        lda #PANEL_X
        sta block_x
        lda #PANEL_Y
        sta block_y
        lda #PANEL_WIDTH
        sta block_w
        lda #3
        sta block_h
        lda #COL_RED
        jsr round_block
.gi_done:
        lda #COL_GREEN
        sta text_paper
        rts

; deck_art runs down each column in turn.
draw_deck:
        lda #<deck_art
        sta .dk_from
        lda #>deck_art
        sta .dk_from+1
        ldx #DECK_X
.dk_column:
        ldy #DECK_Y
        jsr cell_at
        lda #6
        sta .dk_left
.dk_cell:
        lda .dk_from
        sta gfx_src
        lda .dk_from+1
        sta gfx_src+1
        lda #COL_LIGHT_BLUE*16+COL_BLUE
        sta gfx_ink
        jsr put_cell
        clc
        lda .dk_from
        adc #8
        sta .dk_from
        bcc +
        inc .dk_from+1
+       dec .dk_left
        bne .dk_cell
        inx
        cpx #DECK_X+CARD_WIDTH
        bne .dk_column
        lda #COL_BLUE
        jmp round_block
.dk_from: !byte 0, 0
.dk_left: !byte 0

txt_deck:
        !text " LEFT "
        !byte 0

txt_pending:
        !text "PICK UP "
        !byte 0

; -----------------------------------------------------------------------------
; Draw status line (row 24)
; -----------------------------------------------------------------------------
draw_status:
        ldx #1
        ldy #24
        clc
        jsr screen_goto

        ; Clear line first
        lda #' '
        ldx #38
.clear_status:
        jsr text_out
        dex
        bne .clear_status

        ; Reposition
        ldx #1
        ldy #24
        clc
        jsr screen_goto

        lda zp_current_turn
        cmp zp_my_index
        beq .st_mine
        lda HIT_CARDS
        bne .st_was_hit
        lda #<txt_waiting_for
        ldy #>txt_waiting_for
        jsr .st_print
        ldx zp_current_turn
        jmp print_name

.st_mine:
        lda #0
        sta HIT_CARDS           ; old news by our next turn
        lda PENDING_DRAWS
        bne .st_attacked
        lda #<txt_your_turn
        ldy #>txt_your_turn
        bne .st_print
.st_attacked:
        ; Whether we can answer it is for the host to say, so this only says
        ; what has been asked of us.
        ldx ATTACKER
        cpx #NOBODY
        beq .st_somebody
        cpx zp_my_index
        beq .st_came_back
        jsr print_name
        lda #<txt_wants
        ldy #>txt_wants
        bne .st_owed
.st_somebody:
        lda #<txt_attacked
        ldy #>txt_attacked
        bne .st_owed
.st_came_back:
        lda #<txt_came_back
        ldy #>txt_came_back
.st_owed:
        jsr .st_print
        lda PENDING_DRAWS
        jmp print_digit

.st_was_hit:
        ldx HIT_BY
        cpx #NOBODY
        beq .st_picked_up
        cpx zp_my_index
        beq .st_picked_up
        jsr print_name
        lda #<txt_made_you
        ldy #>txt_made_you
        bne .st_hit_count
.st_picked_up:
        lda #<txt_picked_up
        ldy #>txt_picked_up
.st_hit_count:
        jsr .st_print
        lda HIT_CARDS
        jmp print_digit

.st_print:
        sta zp_ptr1
        sty zp_ptr1+1
        jmp screen_print

; Solo: it has just landed, and it is still our turn.
draw_hit_status:
        ldy #24
        jsr screen_clear_row
        ldx #1
        ldy #24
        jsr screen_goto
        jmp .st_was_hit

txt_your_turn:
        !text "YOUR TURN - SELECT AND PRESS P"
        !byte 0
txt_waiting_for:
        !text "WAITING FOR "
        !byte 0
txt_wants:
        !text " WANTS YOU TO PICK UP "
        !byte 0
txt_attacked:
        !text "SOMEONE WANTS YOU TO PICK UP "
        !byte 0
txt_came_back:
        !text "YOUR ATTACK CAME BACK! PICK UP "
        !byte 0
txt_made_you:
        !text " MADE YOU PICK UP "
        !byte 0
txt_picked_up:
        !text "YOU PICKED UP "
        !byte 0

; -----------------------------------------------------------------------------
; Redraw entire game state
; -----------------------------------------------------------------------------
redraw_game:
        jsr draw_players
        jsr draw_discard
        jsr draw_game_info
        jsr draw_hand
        jsr draw_status
        rts
