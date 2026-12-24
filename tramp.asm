;=============================================================================
; Kod mimo loadera v stranke $01: dole (TRAMP) len start boot obrazu, hore
; (TTOP) INIT stub a RUN trampolina, medzi nimi zasobnik. Dole smie program
; pisat (dekoder v zasobniku), hore nie (cl_chk).
;=============================================================================
tramp_load:
    .local tramp, TRAMP_ADR

; boot_go - bootovaci obraz (RUNAD ukazuje sem): ako OS po nahrani z kazety
boot_go:
    jsr call_boot               ; zavadzac na load+6, vracia sa cez rts
    jsr call_casini
    jmp (DOSVEC)
call_boot:
    jmp (RAMLO)
call_casini:
    jmp (CASINI)

; run_boot - boot obraz (main.load_done): QROS OS v RAM dostane spat znaky
; $40-$5F (miesto sablony sandboxu), ROM ostane vypnuta, prerusenia cez
; vektory kopie OS.  Vstup: A = PORTB programu s ROM
run_boot:
    tay
    dey                         ; Y = PORTB bez ROM
    ldx #0
rb_loop:
    iny
    sty PORTB                   ; ROM: originalne znaky
    lda SBX_ADR,x
    dey
    sty PORTB
    sta SBX_ADR,x
    inx
    bne rb_loop
    lda #$40
    sta NMIEN
    cli
    jmp (RUNAD)

    .endl
tramp_len = * - tramp_load
    ert TRAMP_ADR + tramp_len > PG1_END

ttop_load:
    .local ttop, TTOP_ADR

; init - INIT segmentu so zapnutou ROM ako pod DOSom (A = PORTB s ROM z
; cdata.irq_on, prerusenia bezia). INIT smie prepnut PORTB (banky 130XE): banka
; ostava (dalsi segment ide do nej), ROM ide von, inak by sa loader stratil.
; VBI a I=0 az so zapnutou ROM: kopia OS mohla prist o vektory (program pise pod
; ROM). Navrat cez bkvec (main.do_init): sandbox v okne (sbx.after_init), alebo
; bez okna init_nobk - ROM von a spat.
init:
    sta PORTB
    lda #$40
    sta NMIEN
    cli
    jsr call_init
tchk:
    lda $FF00                   ; SMC (main.do_init): je v okne este sablona? INIT
    cmp #$A9                    ; (dekoder) mohol pisat aj nad svoj segment, cize
    bne init_nobk               ; do okna; loader pod ROM je vtedy neporuseny.
tchk2:                          ; sbx.after_init zacina lda #0 = $A9 $00
    lda $FF01
    cmp #$00
    bne init_nobk
    jmp (bkvec)
bkvec:
    dta a(0)
    ert <bkvec = $FF            ; jmp (abs) cez koniec stranky
init_nobk:
    lda #0                      ; prerusenia von skor, nez ROM (vektory kopie OS)
    sta NMIEN
    sei
    lda PORTB
    and #$FE
    sta PORTB
    jmp main.di_ret
call_init:
    jmp (INITAD)

; run - boot obraz: obnovi FP ROM $D800-$DFFF (prepise loader) a spusti program
; s vypnutou ROM (QROS OS). run_rom - XEX: ROM zapne (kopia OS ostava pod nou)
; a spusti program ako pod DOSom. Vstup: A = PORTB programu s ROM, banka z
; posledneho INIT; prerusenia uz bezia (OS v ROM aj v RAM je ten isty).
; run - spusti XEX program s ROM ako pod DOSom: A = PORTB programu s ROM,
; banka z posledneho INIT; VBI a I=0 az so zapnutou ROM (ako init).
run:
    sta PORTB
    lda #$40
    sta NMIEN
    cli
    jmp (RUNAD)

    .endl
ttop_len = * - ttop_load
    ert TTOP_ADR + ttop_len > $0200
    ert TTOP_ADR + ttop_len < $0200 - 7     ; TTOP_ADR posun hore: zasobnik je vzacny
