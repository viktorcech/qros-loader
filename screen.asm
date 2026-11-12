;=============================================================================
; Vypis na obrazovku
;=============================================================================

; scr_on - vlastny display list s jednym textovym riadkom (riadok lezi v pamati
; loadera, takze vypis a program sa neprepisu) do OS tienov a na obrazovku.
; Program, ktory si tiene prepise (nahravaci obrazok), dostane svoj obraz pri
; dalsom scr_sync - ako pod OS VBI. COLOR2 a CHBAS ostavaju z OS.  Nici: A, X
scr_on:
    lda #<dlist
    sta SDLSTL
    lda #>dlist
    sta SDLSTH
    lda #$0E                    ; jas textu
    sta COLOR1
    lda #DMA_ON
    sta SDMCTL
    ert * <> scr_sync           ; pokracuje do scr_sync

; scr_sync - tiene -> hardver, to co robi OS VBI; raz za blok. Farby, PRIOR
; a CHBASE vzdy (rovnaka hodnota nic nespravi), display list a DMACTL len
; pri zmene - ANTIC ich berie hned a obraz by uprostred snimky skocil.
; Nici: A, X
scr_sync:
    ldx #8                      ; PCOLR0-3, COLOR0-4 -> COLPM0-3, COLPF0-3, COLBK
sy_col:
    lda PCOLR0,x
    sta COLPM0,x
    dex
    bpl sy_col
    lda GPRIOR
    sta PRIOR
    lda CHBAS
    sta CHBASE
    lda SDLSTL                  ; rovnaka hodnota nic nespravi, zmena preskoci
    sta DLISTL                  ; raz uprostred snimky (nahravaci obrazok)
    lda SDLSTH
    sta DLISTH
    lda SDMCTL
    sta DMACTL
    rts

; clr_line - riadok vyplni medzerami.  Vystup: A = 0 (halt na to spolieha)
clr_line:
    ldy #39
    lda #0
cl_clr:
    sta scrline,y
    dey
    bpl cl_clr
    rts

; show_name - az 25 znakov nazvu z hlavickoveho bloku (offset $08).
; Nazov konci na $9B alebo $00 (pasky z inych generatorov), inak 25 znakov.
show_name:
    lda name_shown
    bne sn_ret

    ldx #0                      ; X != 0: nazov ma aj iny znak nez medzeru
    ldy #0
sn_scan:
    lda BUFADR+8,y
    beq sn_scanned
    cmp #$9B
    beq sn_scanned
    cmp #$20
    beq sn_space
    inx
sn_space:
    iny
    cpy #25
    bne sn_scan
sn_scanned:
    txa                         ; prazdny nazov neprepisuje znacku
    beq sn_ret

    inc name_shown
    ldy #0
sn_copy:
    lda BUFADR+8,y
    beq sn_fill
    cmp #$9B
    beq sn_fill
    and #$7F                    ; ATASCII -> obrazovy kod
    cmp #$60
    bcs sn_put                  ; $60-$7F: rovnaky kod
    sbc #$1F                    ; C=0: -$20; $20-$5F -> $00-$3F, C=1
    bcs sn_put
    adc #$60                    ; C=0: $00-$1F (+$E0) -> $40-$5F
sn_put:
    sta scrline+NAMECOL,y
    iny
    cpy #25
    bne sn_copy
sn_fill:                        ; za nazvom medzery az po pocitadlo (zmaze
    lda #0                      ; zvysok oznacenia loadera)
sn_fl:
    sta scrline+NAMECOL,y
    iny
    cpy #CNTCOL-NAMECOL
    bne sn_fl
sn_ret:
    rts

; bump_progress - o jeden blok dalej
; Percenta len ak generator dopisal total_blk (pocet blokov celej pasky),
; inak pocitadlo blokov - percenta za segment by pri viacerych segmentoch
; skakali na 100 % a odznova.
bump_progress:
    ldx #3                      ; desiatkove pocitadlo nacitanych blokov
bp_count:
    inc cdig,x
    lda cdig,x
    cmp #10
    bcc bp_counted
    lda #0
    sta cdig,x
    dex
    bpl bp_count
bp_counted:

    lda totblk                  ; nula = pocet blokov pasky nepozname
    ora totblk+1
    beq show_count

    lda acc                     ; acc += 100
    clc
    adc #100
    bcc bp_div
    inc acc+1
bp_div:
    sec
bp_loop:                        ; kym acc >= totblk, uber ho a pripocitaj 1
    sta acc                     ; A = nizky bajt acc
    sbc totblk
    tax
    lda acc+1
    sbc totblk+1
    bcc show_pct                ; acc < totblk
    sta acc+1
    txa
    inc pct                     ; C=1 ostava; pct <= 100, nikdy 0
    bne bp_loop

; show_pct - vypise pct ako tri cislice a znak percenta od stlpca PCTCOL
show_pct:
    lda pct
    ldx #$10-1                  ; stovky ako obrazovy kod cislice
    sec
sp_h:
    inx
    sbc #100
    bcs sp_h
    adc #100                    ; vrati zvysok, C=1 (A + 256)
    ldy #$10-1                  ; desiatky
sp_t:
    iny
    sbc #10
    bcs sp_t
    adc #$10+10                 ; jednotky ako obrazovy kod (C=0)
    sta scrline+PCTCOL+2

    cpx #$10                    ; nulove stovky -> medzera
    bne sp_put
    ldx #0
    cpy #$10                    ; a pod 10 aj nulove desiatky
    bne sp_put
    ldy #0
sp_put:
    stx scrline+PCTCOL
    sty scrline+PCTCOL+1
    lda #$05                    ; obrazovy kod znaku percenta
    sta scrline+PCTCOL+3
    rts

; show_init - vychodzi stav ukazovatela: percenta, alebo text a pocitadlo blokov
show_init:
    lda totblk                  ; pocet blokov pasky zname: percenta,
    ora totblk+1                ; inak text a pocitadlo blokov
    jne show_pct
    ldy #cdata.cnt_end-cdata.cnt_txt-1
wk_cnt:
    lda cdata.cnt_txt,y
    sta scrline+CNTCOL,y
    dey
    bpl wk_cnt
    ert * <> show_count         ; pokracuje do show_count

    ert CNTCOL < NAMECOL + 25 + 1               ; za nazvom aspon medzera
    ert cdata.label_end - cdata.label_txt > CNTCOL - NAMECOL  ; oznacenie po pocitadlo

; show_count - vypise pocitadlo blokov ako styri cislice
show_count:
    ldx #0
sc_lead:                        ; uvodne nuly -> medzery (posledna cislica vzdy)
    lda cdig,x
    bne sc_put
    sta scrline+PCTCOL,x
    inx
    cpx #3
    bne sc_lead
sc_dig:
    lda cdig,x
sc_put:
    ora #$10
    sta scrline+PCTCOL,x
    inx
    cpx #4
    bne sc_dig
    rts

; --- chybove texty (obrazove kody, ukoncene $FF) ----------------------------
msgs
msg_pre     dta d'CHYBA - ', $FF
msg_sync    dta d'NEZNAMY FORMAT', $FF
msg_block   dta d'NECITATELNY BLOK', $FF
msg_norun   dta d'CHYBA RUN ADRESA', $FF
msg_coll    dta d'PREPISUJE LOADER', $FF
msg_end
    ert msg_pre <> msgs
    ert msg_end - msgs > 256
    ert [msg_sync - msg_pre - 1] + [msg_end - msg_coll - 1] > 40

; --- vlastny display list: 24 prazdnych riadkov + jeden textovy riadok -------
dlist
    dta $70,$70,$70
    dta $42, a(scrline)
    dta $41, a(dlist)

    ert [dlist & $FC00] <> [[dlist + 8] & $FC00]        ; DL cez 1K hranicu
    ert [scrline & $F000] <> [[scrline + 39] & $F000]   ; riadok cez 4K hranicu
