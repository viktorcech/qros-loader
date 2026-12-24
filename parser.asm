;=============================================================================
; Chyby - pred vstupom (start sa vola cez jmp), v dosahu kratkych vetvi
; parsera (vstupy su tesne pred start). Kazdy ldx preskoci dalsie cez
; bit abs ($2C).
;=============================================================================
; halt - X = cislo chyby: text za "CHYBA - " a farba okraja
    ert * <> MAIN_ADR           ; sandbox overuje prve dva bajty: txa / pha
halt:                           ; I=1 vzdy (entry, ttop.init konci sei)
    txa
    pha
    jsr cdata.motor_off
    jsr scr_on                  ; nas riadok na obrazovke, NMI von
    jsr clr_line                ; konci s A = 0
    tax                         ; X = stlpec 0
    tay                         ; Y = text "CHYBA - " (msg_pre = msgs)
    jsr hl_copy
    pla
    tay
    lda cdata.err_col,y
    pha
    lda cdata.err_msg,y
    tay
    jsr hl_copy
    pla
halt_loop:
    sta COLBK
    jmp halt_loop

hl_copy:                        ; text od msgs+Y po $FF na stlpec X
    lda msgs,y
    bmi hl_ret
    sta scrline,x
    inx
    iny
    bne hl_copy
hl_ret:
    rts

no_run:
    ldx #1
    dta $2C
e_sync:
    ldx #0
    dta $2C
e_coll:
    ldx #2
    jmp halt

start:                          ; stav, obrazovku a klavesu vybavil stub
    jsr ser_init                ; POKEY prijem + motor

;=============================================================================
; Parser Atari binarneho formatu (streamovany priamo z pasky)
;=============================================================================
    jsr getbyte                 ; FF FF = binarny format, inak bootovaci obraz
    jcs e_sync
    cmp #$FF
    jne boot_img
    jsr getbyte
    jcs e_sync
    cmp #$FF
    jne e_sync

seg_loop:
    jsr getbyte                 ; zaciatocna adresa segmentu
    jcs load_done               ; korektny koniec medzi segmentmi
    sta DSTY
    jsr getbyte
    jcs e_sync
    sta DPAGE

    and DSTY                    ; $FFFF = dalsia (volitelna) FF FF hlavicka
    cmp #$FF
    beq seg_loop

    jsr getbyte                 ; koncova adresa segmentu (docasne v SEGCNT)
    jcs far_sync                ; (e_sync uz mimo dosahu, far_sync hned za nami)
    sta SEGCNT
    jsr getbyte
    jcs far_sync
    sta SEGCNT+1

    lda DSTY                    ; SEGCNT = start - end - 1 = -dlzka
    sbc SEGCNT                  ; C=0 z getbyte odcita tu jednotku
    sta SEGCNT
    lda DPAGE
    sbc SEGCNT+1
    sta SEGCNT+1
    bcc seg_ok                  ; start > end -> poskodeny subor
far_sync:
    jmp e_sync                  ; aj pre dalsie vetvy mimo dosahu e_sync
cl_eof:                         ; koniec pasky uprostred segmentu je chyba; pri
    lda bootimg                 ; boot obraze moze byt posledny zaznam kratsi,
    jeq far_sync                ; nez hovori hlavicka - OS bootu to nevadi
    jmp load_done
cl_more:                        ; blok minuty -> dalsi (bufcnt 1..128); mimo
    jsr next_block              ; slucky behov, aby jej koniec dosiahol cl_run
    bcs cl_eof                  ; koniec pasky uprostred segmentu
    lda #0
    sta bufpos
    lda bufcnt                  ; Z=0
    bne cl_avail
seg_ok:


;-----------------------------------------------------------------------------
; Kopirovanie segmentu po behoch: beh = zvysok bloku, zvysok segmentu alebo
; zvysok stranky ciela, co je najkratsie - beh nikdy neprekroci stranku, takze
; obe strany idu cez abs,x s X hore k nule (operandy su posunute o koniec
; behu - 256). Zahodeny beh (hardver $D0-$D7) sa zapisuje spat do zdroja:
; prepis tym istym bajtom nic nespravi. Chranena stranka je chyba hned - INIT
; by inak bezal bez svojho kodu (zasobnik: napr. dekoder v $0100-$01A3).
; Vstup: DPAGE:DSTY = ciel, SEGCNT = -dlzka (aj z boot_img).
;-----------------------------------------------------------------------------
copy_seg:
cl_run:
    jsr rb_poll                 ; rychla paska: dalsi blok uz moze prichadzat
    lda bufcnt                  ; A = zvysok bloku (bufpos <= bufcnt)
    sec
    sbc bufpos
    beq cl_more                 ; blok minuty: dalsi blok (cl_more je pred nami)
cl_avail:                       ; A = zvysok bloku (1..128)
    ldx SEGCNT+1                ; zvysok segmentu >= 256 -> cely zvysok bloku
    inx
    bne cl_blk
    tax
    clc
    adc SEGCNT                  ; C=1: zvysok bloku >= zvysok segmentu (-SEGCNT)
    txa
    bcc cl_blk
    lda #0                      ; beh = -SEGCNT (C=1 z adc)
    sbc SEGCNT
cl_blk:                         ; A = min(blok, segment), 1..128
    tax
    jsr cl_chk                  ; Y = stranka zapisu (0 = zahodit); C=1 chranena
    jcs e_coll                  ; do zasobnika alebo loadera ide bajt: chyba hned
    txa
    clc
    adc DSTY                    ; koniec behu v stranke ciela
    bcc cl_fit                  ; < 256
    beq cl_fit                  ; = 256: presne po koniec stranky (C=1)
    lda #0                      ; cez koniec stranky: beh = 256 - DSTY
    sbc DSTY                    ; (C=1; DSTY != 0, takze potom C=0)
    tax
    lda #0                      ; koniec behu = 256
    sec
cl_fit:                         ; X = beh, A = koniec behu = novy DSTY, C = (koniec = 256)
    sta cl_st+1
    sta DSTY
    bne cl_hi                   ; Z z poslednej ALU operacie (adc / lda #0)
    inc DPAGE                   ; dalsi beh zacina v dalsej stranke
cl_hi:
    tya                         ; stranka zapisu - 1 + C (inc, sta, bne C nemenia)
    adc #$FF
    sta cl_st+2
    txa
    clc
    adc SEGCNT                  ; SEGCNT += beh
    sta SEGCNT
    bcc cl_lim
    inc SEGCNT+1
    clc
cl_lim:                         ; C=0
    txa
    adc bufpos                  ; koniec behu = nova pozicia v bufri (<= 128)
    sta bufpos
    adc #<[BUFADR+3-256]        ; C=0; lda base,x s X = -beh..-1; bez prenosu
    sta cl_ld+1                 ; (ert nizsie), vysoky bajt operandu je pevny
    tya
    bne cl_go
    lda cl_ld+1                 ; zahodeny beh: ciel = zdroj
    sta cl_st+1
    lda #>[BUFADR+3-256]
    sta cl_st+2
cl_go:
    txa
    eor #$FF                    ; X = -beh, ide hore k nule
    tax
    inx

; 15 cyklov na bajt (citanie krizi stranku: operand je o stranku nizsie).
cl_ld:
    lda a:BUFADR+3-256,x        ; SMC nizky bajt: + koniec behu
cl_st:
    sta a:$0000,x               ; SMC: ciel + koniec behu - 256, alebo zdroj
    inx
    bne cl_ld
    ert >cl_ld <> >*            ; slucka v jednej stranke

    lda SEGCNT
    ora SEGCNT+1
    bne cl_run                  ; segment pokracuje v dalsom bloku

;-----------------------------------------------------------------------------
; Segment nacitany - ak sa zmenil INITAD, zavolame ho (rovnako ako DOS)
;-----------------------------------------------------------------------------
    lda INITAD+1                ; segment nastavil INIT? (0 = nie)
    jeq seg_loop

; INIT v neuplnom (poslednom) bloku: na rychlej paske ide koncovy blok hned za
; nim a zastavena paska by ho minula. Bajt do 4,1 ms = uz ide, dalej sa necita.
do_init:
    lda bufcnt
    bmi di_stop                 ; 128 = uplny blok
    lda #TMO_EOF
    jsr sbyte
    bcs di_stop                 ; ticho: medzera 39 ms
    inc eof
di_stop:
    jsr zp_swap                 ; INIT vidi nultu stranku programu
    jsr cdata.motor_off               ; paska stoji, kym INIT bezi (dekoder, cakanie):
                                ; medzera 39 ms by inak nestacila a bloky by usli
; Sandbox (sandbox.asm): okno 18 stranok nad najvyssou nahranou strankou, ak
; je pod $BC: stranka 0 kod, 1-8 zaloha loadera, 9-17 miesto pre data programu.
; Po INIT sa vracia cez ttop.bkvec do okna; bez okna do ttop.init_nobk.
    lda #<ttop.init_nobk
    sta ttop.bkvec
    lda #>ttop.init_nobk
    sta ttop.bkvec+1
    ldy pflag                   ; data programu uz cakaju v okne: okno ostava
    beq di_new
    ldy winpg
    bne di_win                  ; vzdy (winpg != 0)
di_new:
    ldy hipage
    iny                         ; Y = stranka okna
    cpy #$BC-17                 ; 18 stranok musi skoncit pod $BC
    bcs di_go                   ; niet miesta
di_win:
    sty winpg
    sty tc_st+2
    sty ttop.tchk+2             ; kontrola sablony v okne po INIT
    sty ttop.tchk2+2
    sty p1+2
    sty p2+2
    sty p3+2
    ldx #0
tc_loop:                        ; sablona do stranky 0 okna
    lda SBX_ADR,x
tc_st:
    sta $FF00,x                 ; SMC: okno
    inx
    cpx #sbx_len
    bne tc_loop
    tya
    clc
    adc #1                      ; zaloha do stranok 1-8
    sta bk_dst+2
p2:
    sta $FF00+[sbx.pg_bak+1-SBX_ADR]
    adc #8                      ; C=0: data programu do stranok 9-16
p1:
    sta $FF00+[sbx.pg_data+1-SBX_ADR]
p3:
    sta $FF00+[sbx.pg_data2+1-SBX_ADR]
    ldx #0
bk_loop:
bk_src:
    lda $D800,x                 ; LOADER_LO
bk_dst:
    sta $FF00,x                 ; SMC: okno
    inx
    bne bk_loop
    inc bk_src+2
    inc bk_dst+2
    lda bk_src+2
    cmp #LOADER_HI
    bne bk_loop
    lda #LOADER_LO
    sta bk_src+2                ; zdroj spat pre dalsi INIT
    lda #0
    sta ttop.bkvec              ; navrat z INIT do okna (sbx.after_init = stranka 0)
    sty ttop.bkvec+1
di_go:
    jsr cdata.irq_on
    jmp ttop.init               ; ako pod DOS: ROM, VBI aj IRQ (A = PORTB s ROM);
di_ret:                         ; vracia sa sem cez ttop.bkvec (nie rts)
    sei
    lda #0
    sta NMIEN
    sta INITAD+1
    jsr zp_swap                 ; co v nej INIT zmenil, ostava v tieni
    jsr scr_sync                ; obraz podla tienov (INIT ich mohol zmenit)
    jsr ser_init                ; INIT mohol zmenit POKEY; motor znova
    jmp seg_loop

;-----------------------------------------------------------------------------
; Bootovaci obraz (ako OS boot z kazety): hlavicka = priznaky,
; pocet 128-bajtovych zaznamov, load, init. Cely obraz aj s hlavickou ide na
; load - jej bajty su este v bufri, bufpos sa vrati na 0. Spusta ho
; tramp.boot_go cez RAMLO (load+6) a CASINI (v tieni nultej stranky).
;-----------------------------------------------------------------------------
bi_sync:
    jmp e_sync                  ; chyby hlavicky (e_sync mimo dosahu vetvi)
boot_img:
    sta DFLAGS
    jsr getbyte                 ; pocet zaznamov -> SEGCNT = -(zaznamy * 128)
    bcs bi_sync
    sta DBSECT
    beq bi_sync                 ; 0 zaznamov nie je obraz
    sta bootimg
    lsr                         ; cele stranky, C = +128 B
    eor #$FF                    ; A = -stranky - 1 (eor C nemeni)
    tax
    lda #0
    ror                         ; A = $80 pri neparnom pocte, inak 0
    bne bi_cnt
    inx                         ; parny pocet: -stranky, 0 B navyse
bi_cnt:
    sta SEGCNT
    stx SEGCNT+1
    jsr getbyte                 ; load
    bcs bi_sync
    sta DSTY
    sta BOOTAD
    jsr getbyte
    bcs bi_sync
    sta DPAGE
    sta BOOTAD+1
    jsr getbyte                 ; init -> CASINI
    bcs bi_sync
    sta ZPSHAD+CASINI
    jsr getbyte
    bcs bi_sync
    sta ZPSHAD+CASINI+1
    lda DSTY                    ; RAMLO = load + 6; C=0 z getbyte (bcs nevykonane)
    adc #6
    sta ZPSHAD+RAMLO
    lda DPAGE
    adc #0
    sta ZPSHAD+RAMLO+1
    lda #<tramp.boot_go
    sta RUNAD
    lda #>tramp.boot_go
    sta RUNAD+1
    lda #0                      ; hlavicka je sucast obrazu
    sta bufpos
    jmp copy_seg

; cl_chk - stranka zapisu behu podla DPAGE: $00 -> tien ZPSHAD, $01 priamo po
; PG1_END (vyssie zasobnik a trampolina: kolizia), stranky loadera -> kolizia,
; $D0-$D7 hardver (zahodit), vsetko ostatne priamo (aj kopia OS pod ROM).
; Vstup: X = beh.  Vystup: Y = stranka zapisu, 0 = zahodit; C=1 chranena.
; Nici: Y (A nie)
cl_chk:
    ldy DPAGE
    beq ck_zp
    cpy #1
    beq ck_pg1                  ; C=1 z cpy
    cpy #$D0
    bcc ck_ram                  ; RAM pod $D000
    cpy #LOADER_HI
    bcs ck_free                 ; kopia OS za loaderom
    cpy #LOADER_LO              ; C=1 loader ($D8-$DF), C=0 hardver ($D0-$D7)
ck_drop:
    ldy #0
    rts
ck_ram:                         ; najvyssia stranka pod $BC: nad nou je miesto na zalohu
    cpy #$BC
    bcs ck_free
    cpy hipage
    bcc ck_free
    sty hipage
    bcs ck_free                 ; C=1 z cpy: vzdy
ck_zp:
    ldy #>ZPSHAD
ck_free:
    clc
    rts
ck_pg1:                         ; stranka $01: koniec behu DSTY + X <= PG1_END
    txa
    adc DSTY                    ; C=1: A = koniec + 1, C=1 = cez koniec stranky
    bcs ck_drop
    cmp #<[PG1_END+2]
    bcs ck_drop
    txa                         ; A = beh spat; C=0, Y=1
    rts

; zp_swap - vymeni nultu stranku s tienom: pred INIT a RUN dostane program
; svoju, po INIT ide jeho stav do tiena (loaderu je jedno, co v nej ostane).
; Nici: A, X, Y
zp_swap:
    ldx #0
zw_loop:
    lda $00,x
    ldy ZPSHAD,x
    sta ZPSHAD,x
    sty $00,x
    inx
    bne zw_loop
    rts

;=============================================================================
; Koniec nahravania - motor stop, nulta stranka a PORTB programu, spustenie
;=============================================================================
load_done:
    jsr cdata.motor_off
    lda RUNAD+1                 ; RUN musi byt nastaveny (0 = nie)
    jeq no_run
; Obraz ako pod DOSom: tiene, ktore loader prepisal a program nie, dostanu stav
; OS spred loadera zo zasobnika (start). Vlastny display list alebo vypnute DMA
; zo segmentu/INIT ostava (aj 3 B na zasobniku). DL pod ROM moze byt len nas.
    ldy #>cdata.dlist
    cpy SDLSTH
    bne ld_scr
    pla                         ; SDMCTL OS
    tax
    pla                         ; display list OS
    sta SDLSTH
    pla
    sta SDLSTL
    lda SDMCTL
    cmp #DMA_ON                 ; stale nase zo scr_on?
    bne ld_scr
    stx SDMCTL
ld_scr:
    jsr scr_sync
    jsr zp_swap
    jsr cdata.irq_on                  ; A = PORTB programu s ROM
    ldx bootimg
    beq ld_xex
    jmp tramp.run_boot          ; boot obraz: QROS OS v RAM (handler C:), ROM von
ld_xex:                         ; XEX: standardna OS v ROM ako pod DOSom
    ldx pflag
    beq ld_go
    ldx winpg                   ; data programu z okna spat na $D800-$DFFF, potom RUN
    stx ld_sbx+2
ld_sbx:
    jmp $FF00+[sbx.before_run-SBX_ADR]
ld_go:
    jmp ttop.run
