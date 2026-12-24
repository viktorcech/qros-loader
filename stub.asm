;=============================================================================
; Bootovacia hlavicka (6 bajtov).
; OS ju precita z prveho zaznamu pasky, nacita `records` x 128 bajtov na
; LOADADR, skopiruje init vektor do CASINI a skoci na LOADADR+6.
; V XEX zostaveni je neskodna - len sa nahra do pamate.
;=============================================================================
    dta $00                                 ; priznaky
    dta [[blob_end - LOADADR + 127] / 128]  ; pocet 128-bajtovych zaznamov
    dta a(LOADADR)                          ; adresa nahrania
    dta a(boot_rts)                         ; init vektor -> CASINI

;=============================================================================
; Stub (LOADADR + 6): skopiruje OS ROM do RAM, presunie loader pod ROM a
; pripravi trampolinu. Bezi raz, potom jeho pamat patri programu.
;=============================================================================
entry:
    sei
    cld
    ldx #<[TTOP_ADR-1]          ; zasobnik pod trampolinou na vrchu stranky $01
    txs
    ldx #0
    stx NMIEN                   ; ziadne DLI/VBI
    stx DMACTL                  ; obraz von pocas kopirovania

    lda PORTB                   ; bez BASICu; bit 0: ROM zapnuta / vypnuta
    ora #$03
    sta cr_on+1
    and #$FE
    sta cr_off+1

    lda #$C0                    ; OS ROM -> RAM: $C000-$CFFF a $E000-$FFFF
    ldx #$D0                    ; ($D800-$DFFF obnovi trampolina pred startom)
    jsr copy_rom
    lda #$E0
    ldx #0
    jsr copy_rom

; QROS OS: upravy kopie OS (qrosos.inc) - behy
; [adresa, dlzka, bajty...], koniec dlzka 0. ROM je vypnuta.
    lda #<qrosos
    sta QSRC
    lda #>qrosos
    sta QSRC+1
qr_next:
    ldy #2
    lda (QSRC),y                ; dlzka behu (1..255); 0 = koniec
    beq qr_done
    tax                         ; X = dlzka (qr_adv X nemeni)
    dey
    lda (QSRC),y                ; adresa (aj nulta stranka)
    sta QDST+1
    dey
    lda (QSRC),y
    sta QDST
    lda #3                      ; QSRC += 3 (hlavicka behu)
    jsr qr_adv
    ldy #0
qr_copy:
    lda (QSRC),y
    sta (QDST),y
    iny
    dex
    bne qr_copy
    tya                         ; Y = dlzka behu: QSRC += dlzka
    jsr qr_adv
    jmp qr_next
qr_adv:
    clc
    adc QSRC
    sta QSRC
    bcc qa_ret
    inc QSRC+1
qa_ret:
    rts
qr_done:
    jsr QROSOS_INIT             ; inicializacia QROS handlera (CIN v kopii OS)

    ldx #0
    ldy #>[MAIN_LEN+255]        ; hlavny kod na MAIN, po celych strankach
mv_loop:
mv_src:
    lda main_load,x
mv_dst:
    sta MAIN_ADR,x
    inx
    bne mv_loop
    inc mv_src+2
    inc mv_dst+2
    dey
    bne mv_loop

zs_loop:                        ; tien nultej stranky = jej sucasny stav
    lda $00,x
    sta ZPSHAD,x
    inx
    bne zs_loop

    ldx #tramp_len-1            ; start boot obrazu na dno stranky $01
tr_copy:
    lda tramp_load,x
    sta TRAMP_ADR,x
    dex
    bpl tr_copy

    ldx #ttop_len-1             ; INIT stub a RUN trampolina na vrch stranky $01
tt_copy:
    lda ttop_load,x
    sta TTOP_ADR,x
    dex
    bpl tt_copy

    ldx #cdata_len-1            ; konstantne data pod ROM
cd_copy:
    lda cdata_load,x
    sta CDATA_ADR,x
    dex
    bpl cd_copy

    ldx #0                      ; sablona sandboxu pod ROM (miesto znakov $40-$5F)
sb_copy:
    lda sbx_load,x
    sta SBX_ADR,x
    inx
    cpx #sbx_len
    bne sb_copy

; Jednorazovy stav loadera (premenne pod ROM, ROM je vypnuta)
    lda #0
    ldx #zvars_end - zvars      ; vynulovanie stavu
clr_vars:
    sta zvars-1,x
    dex
    bne clr_vars
    sta INITAD+1                ; vysoky bajt 0 = INIT/RUN nenastaveny
    sta RUNAD+1

; Skusane delice: zadany, o krok mensi, druha bezna QROS rychlost, o krok
; mensia. Prijimac musi byt o kusok rychlejsi nez paska, pomalsi necita.
; 6600: krok 4 (127 = 6617, 123 = 6826) - realna paska 6595 ide hned prvym,
;   zaznam z emulatora ma presne 6617 a jeho dekoder vzorkuje bity neskoro,
;   precita ho az prijimac o ~3 % rychlejsi.
; 9600: krok 2 (86 = 9535, 84 = 9745) - paska s 9600 baud (generator, A8
;   Pico SIO posiela 9615) je rychlejsia nez 86, a 82 (9944) je uz priliz
;   rychly; 84 ju precita.
; Delice su 8-bitove (AUDF4 = 0), z baudiv sa cita len nizky bajt.
    lda baudiv
    sta baudtab
    ldx #POKEY_AUDF_6600
    ldy #POKEY_STEP_9600
    cmp #POKEY_AUDF_9600
    beq bi_alt
    ldx #POKEY_AUDF_9600
    ldy #POKEY_STEP_6600
bi_alt:                         ; X = druha rychlost, Y = krok zadanej
    stx baudtab+2
    sty baudtab+1               ; krok docasne v cieli
    sec
    sbc baudtab+1
    sta baudtab+1
    tya
    eor #POKEY_STEP_6600^POKEY_STEP_9600    ; krok druhej rychlosti
    sta baudtab+3
    txa
    sec
    sbc baudtab+3
    sta baudtab+3

    lda #2                      ; datove bloky zacinaju indexom 2
    sta exp_lo
    lda total_blk               ; parametre z konca blobu - blob program prepise
    sta totblk
    lda total_blk+1
    sta totblk+1

    lda #3
    sta hipage                  ; zaloha loadera pri INIT najskor od $0400

    jsr cdata.motor_off         ; motor stal uz po boote OS - cakame na klavesu
    lda SDLSTL                  ; obraz OS spred loadera na zasobnik (sme na dne):
    pha                         ; load_done ho vrati programu, ak si nenastavi vlastny
    lda SDLSTH
    pha
    lda SDMCTL
    pha
    jsr main.clr_line
    ldy #label_end-label_txt-1  ; oznacenie loadera, kym nepride nazov
    jsr si_text
    jsr main.scr_on
; klavesa (SKSTAT bit 2 = 0): najprv pustenie (klavesa z bootu), potom stlacenie
wait_key:
    lda #$04
wk_up:
    bit SKSTAT
    beq wk_up
wk_down:
    bit SKSTAT
    bne wk_down
; vychodzi stav ukazovatela: percenta, ak je znamy pocet blokov, inak pocitadlo
    lda totblk
    ora totblk+1
    beq si_count
    jsr main.show_pct
    bne si_go                   ; Z=0: konci lda #$05
si_count:
    ldy #cnt_end-label_txt-1    ; to iste oznacenie a za nim BLOK
    jsr si_text
    jsr main.show_count
si_go:
    jmp main.start

si_text:                        ; Y+1 znakov od label_txt na zaciatok riadku
    lda label_txt,y
    sta scrline+NAMECOL,y
    dey
    bpl si_text
    rts
label_txt   dta d'QROS LOADER V2.2, W1K 2026 (AI)'
label_end
cnt_txt     dta d'BLOK'
cnt_end
    ert CNTCOL < NAMECOL + 25 + 1               ; za nazvom aspon medzera
    ert label_end - label_txt <> CNTCOL - NAMECOL  ; BLOK hned za oznacenim

; copy_rom - stranky A az X-1 (X = 0: po $FFFF) z OS ROM do RAM pod nou.
; Pod ROM sa zapisuje len pri vypnutej ROM, preto sa PORTB prepina po bajte.
; Konci s vypnutou ROM.  Nici: A, X, Y
copy_rom:
    sta cr_src+2
    sta cr_dst+2
    stx cr_end+1
    ldx #0
cr_off:
    ldy #0                      ; SMC: PORTB bez ROM (v Y pocas celej kopie)
cr_loop:
cr_on:
    lda #0                      ; SMC: PORTB s ROM
    sta PORTB
cr_src:
    lda $FF00,x
    sty PORTB
cr_dst:
    sta $FF00,x
    inx
    bne cr_loop
    inc cr_src+2
    inc cr_dst+2
    lda cr_dst+2
cr_end:
    cmp #0                      ; SMC: koncova stranka
    bne cr_loop
boot_rts:
    rts
