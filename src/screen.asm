; =============================================================================
; SCREEN MODULE - CODE
; =============================================================================
; Text and layout. The picture itself is drawn by table.asm.
;
; NOTE: This file contains executable code.
; Include AFTER the program counter is set (after * = $0810)
; Screen constants are in screen_defs.asm

; =============================================================================
; SCREEN SUBROUTINES
; =============================================================================

; Show an empty table
screen_init:
        jsr table_init

        ; Clear the words as well (PETSCII $93)
        lda #$93
        jsr text_out

        ; Set text color to white
        lda #COL_WHITE
        sta $0286               ; Current text color

        rts

; -----------------------------------------------------------------------------
; Print null-terminated string
; Input: zp_ptr1 = pointer to string
; Clobbers: A, Y
; -----------------------------------------------------------------------------
screen_print:
        ldy #0
-
        lda (zp_ptr1),y
        beq +
        jsr text_out
        iny
        bne -
+
        rts

; -----------------------------------------------------------------------------
; Print string at X,Y position
; Input: X = column (0-39), Y = row (0-24), zp_ptr1 = string pointer
; Clobbers: A, X, Y
; -----------------------------------------------------------------------------
screen_print_at:
        clc
        jsr screen_goto                ; Set cursor position
        jsr screen_print
        rts

; -----------------------------------------------------------------------------
; Set cursor position
; Input: X = column (0-39), Y = row (0-24)
; Clobbers: flags
; -----------------------------------------------------------------------------
screen_goto:
        ; Our callers use X=column, Y=row. KERNAL PLOT expects the reverse.
        ; Preserve the caller's registers, including the line character in A.
        pha
        txa
        pha
        tya
        tax
        pla
        tay
        clc
        jsr PLOT
        tya
        pha
        txa
        tay
        pla
        tax
        pla
        rts

; Leave column 39 unused: CHROUT there links two physical rows into one
; logical line (and scrolls on row 24). All table writers use columns 0-38.
; Input Y=row. Clobbers A,X,Y.
screen_clear_row:
        ldx #0
        jsr screen_goto
        lda #' '
        ldx #39
        jsr screen_repeat_char
        rts

; -----------------------------------------------------------------------------
; Set text color
; Input: A = color (0-15)
; Clobbers: nothing
; -----------------------------------------------------------------------------
screen_set_color:
        sta $0286
        rts

; -----------------------------------------------------------------------------
; Print a single character multiple times
; Input: A = character, X = count
; Clobbers: A, X
; -----------------------------------------------------------------------------
screen_repeat_char:
        stx zp_temp1
-
        jsr text_out
        dec zp_temp1
        bne -
        rts

; =============================================================================
; GAME SCREEN LAYOUT
; =============================================================================

; -----------------------------------------------------------------------------
; Draw the game title bar (centered at row 0)
; -----------------------------------------------------------------------------
draw_title:
        ldx #12                 ; Column (center "RACHEL V1.0")
        ldy #0                  ; Row 0
        clc
        jsr screen_goto

        ldx #0
-
        lda txt_title,x
        beq +
        jsr text_out
        inx
        bne -
+
        rts

txt_title:
        !text "RACHEL V1.0"
        !byte 0

; -----------------------------------------------------------------------------
; Draw the parts of the table that stay put: the title and the keys
; -----------------------------------------------------------------------------
draw_game_screen:
        jsr draw_title

        ldx #1
        ldy #BAR_ROW
        lda #<txt_controls
        sta zp_ptr1
        lda #>txt_controls
        sta zp_ptr1+1
        jmp screen_print_at

txt_controls:
        !raw "<-> MOVE  SPACE SELECT  P PLAY  D DRAW"
        !byte 0
