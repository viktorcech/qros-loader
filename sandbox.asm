;=============================================================================
; Sandbox pre INIT: kopia tohto kodu bezi v okne (18 stranok volnej RAM nad
; hipage, main.do_init): stranka 0 tento kod, 1-8 zaloha loadera, 9-16 miesto
; pre data programu z $D800-$DFFF, 17 pre jeho data zo stranky SBX_ADR.
; Pozicne nezavisly kod (ziadne absolutne odkazy na seba);
; ukazovatele v ZP $CB-$CE patria programu, preto idu na zasobnik. Sablona
; sidli pod ROM na SBX_ADR (znaky $40-$5F kopie OS; boot obraz ich dostane
; spat v main.load_done).
;=============================================================================
sbx_load:
    .local sbx, SBX_ADR

; after_init - navrat z INIT (ttop.init: jmp (bkvec)), ROM lubovolna.
; Neporuseny loader: rovno do main.di_ret. Prepisany (program si uklada data pod
; ROM): jeho data z $D800-$DFFF odlozit do okna, loader vratit zo zalohy.
after_init:                     ; prve dva bajty ($A9 $00) overuje ttop.init
    lda #0                      ; ziadne prerusenia s vypnutou ROM: kopia OS
    sta NMIEN                   ; mohla prist o vektory (program pisal pod ROM)
    sei
    lda PORTB
    and #$FE
    sta PORTB                   ; ROM von: loader alebo jeho trosky
    lda MAIN_ADR                ; main.halt: txa / pha = $8A $48
    cmp #$8A
    bne damaged
    lda MAIN_ADR+1
    cmp #$48
    bne damaged
    jmp main.di_ret
damaged:
    lda $CB
    pha
    lda $CC
    pha
    lda $CD
    pha
    lda $CE
    pha
    ldy #0
    sty $CB
    sty $CD
    lda #LOADER_LO
    sta $CC
pg_data:
    lda #0                      ; SMC (main.do_init): stranka odlozenych dat
    sta $CE
    ldx #8
sv_loop:                        ; $D800-$DFFF -> okno
    lda ($CB),y
    sta ($CD),y
    iny
    bne sv_loop
    inc $CC
    inc $CE
    dex
    bne sv_loop
    lda #>SBX_ADR               ; aj stranka programu z miesta sablony -> okno + 17
    sta $CC
sv2_loop:
    lda ($CB),y
    sta ($CD),y
    iny
    bne sv2_loop
    sty $CB                     ; Y = 0
    sty $CD
pg_bak:
    lda #0                      ; SMC: stranka zalohy loadera (okno + 1)
    sta $CC
    dec $CC                     ; okno + 0 = tento kod: spat pod ROM na SBX_ADR,
    lda #>SBX_ADR               ; INIT mohol prepisat aj sablonu pod ROM
    sta $CE
tp_loop:
    lda ($CB),y
    sta ($CD),y
    iny
    bne tp_loop
    inc $CC                     ; okno + 1: zaloha -> $D800-$DFFF
    lda #LOADER_LO
    sta $CE
    ldx #8
rs_loop:
    lda ($CB),y
    sta ($CD),y
    iny
    bne rs_loop
    inc $CC
    inc $CE
    dex
    bne rs_loop
    inc pflag                   ; data programu cakaju v okne na RUN
    pla
    sta $CE
    pla
    sta $CD
    pla
    sta $CC
    pla
    sta $CB
    jmp main.di_ret

; before_run - pred RUN (main.load_done, pflag != 0): data programu spat na
; $D800-$DFFF, potom PORTB programu a RUN.  Vstup: A = PORTB programu
before_run:
    pha
    lda PORTB
    and #$FE
    sta PORTB
    lda $CB
    pha
    lda $CC
    pha
    lda $CD
    pha
    lda $CE
    pha
    ldy #0
    sty $CB
    sty $CD
pg_data2:
    lda #0                      ; SMC: stranka odlozenych dat
    sta $CC
    lda #LOADER_LO
    sta $CE
    ldx #8
br_loop:
    lda ($CB),y
    sta ($CD),y
    iny
    bne br_loop
    inc $CC
    inc $CE
    dex
    bne br_loop
    lda #>SBX_ADR               ; a jeho stranka z okna + 17 spat na miesto sablony
    sta $CE
br2_loop:
    lda ($CB),y
    sta ($CD),y
    iny
    bne br2_loop
    pla
    sta $CE
    pla
    sta $CD
    pla
    sta $CC
    pla
    sta $CB
    pla
    sta PORTB
    jmp (RUNAD)

    .endl
sbx_len = * - sbx_load
    ert sbx_len > 256
