;=============================================================================
; Data a kratky kod pod ROM (stub ich skopiruje na CDATA): tabulky chyb, display
; list, motor_off, irq_on
;=============================================================================
cdata_load:
    .local cdata, CDATA_ADR
err_col     dta ERR_SYNC, ERR_NORUN, ERR_COLL
err_msg     dta main.msg_sync-main.msgs, main.msg_norun-main.msgs, main.msg_coll-main.msgs

; --- vlastny display list: 24 prazdnych riadkov + jeden textovy riadok -------
dlist
    dta $70,$70,$70
    dta $42, a(scrline)
    dta $41, a(dlist)

    ert [dlist & $FC00] <> [[dlist + 8] & $FC00]        ; DL cez 1K hranicu
    ert [scrline & $F000] <> [[scrline + 39] & $F000]   ; riadok cez 4K hranicu

; motor_off - motor stop, COMMAND do H (600 Bd cesta), POKEY ticho.  Nici: A
motor_off:
    lda #$3C
    sta PACTL
    sta PBCTL
    lda #0
    sta AUDC3
    sta AUDC4
    rts

; irq_on - obvykle IRQ (BREAK + klavesnica) a VBI cez vektory kopie OS: pred
; INIT a pred startom programu.  Vystup: A = PORTB programu s ROM (ttop)
irq_on:                         ; VBI a I=0 zapne az kod v stranke $01 s ROM
    lda #$C0
    sta POKMSK
    sta IRQEN
    lda PORTB
    ora #$01
    rts
    .endl
cdata_len = * - cdata_load
    ert cdata_len > 128
    ert CDATA_ADR + cdata_len > ZPSHAD              ; data sa zmestia pred tien
