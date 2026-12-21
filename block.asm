;=============================================================================
; getbyte - dalsi datovy bajt XEX prudu (hlavicky segmentov)
; Vystup: A = bajt (N, Z z neho), C=0.  C=1 = koniec suboru (EOF blok).
; Nici: X, Y
;=============================================================================
getbyte:
    ldx bufpos
    cpx bufcnt
    bcc gb_have

    jsr next_block
    bcs gb_ret
    ldx #0

gb_have:                        ; C=0: z bcc aj z nevykonaneho bcs
    inx
    stx bufpos                  ; pozicia za bajtom
    lda BUFADR+2,x              ; bajt, N a Z z neho (boot_img: beq)
gb_ret:
    rts

;=============================================================================
; next_block - nacita dalsi POUZITELNY datovy blok do buffra
; Vystup: C=0 blok pripraveny (bufcnt = 1..128 platnych bajtov)
;         C=1 nacitany koncovy blok
;=============================================================================
next_block:
nb_next:
    jsr read_block
    bcs nb_bad                  ; timeout alebo zly kontrolny sucet

    lda BUFADR+2                ; typ bloku
    cmp #$FC
    beq nb_data
    cmp #$FA
    beq nb_data
    cmp #$FD
    beq nb_header
    cmp #$FE
    bne nb_next                 ; nastavovaci ($FF) a neznamy blok preskocime
    jsr data_yet                ; koncovy blok cudzieho programu (paska pustena
    bcc nb_next                 ; uprostred) sa preskoci, hladame dalej
    rts                         ; koniec suboru, C=1 z data_yet

; Blok sa necita: preskoci sa. Ak zacal po medzere (ciste) a datove bloky este
; neprisli, je zla rychlost - skusime dalsiu z tabulky. Od prveho datoveho
; bloku sa rychlost nemeni (sum v medzere by ju prepol na zlu).
nb_bad:                         ; Z = (gapcur = 0) z read_block (lda pred rts)
    beq nb_next                 ; vbehli sme do stredu bloku
    jsr data_yet
    bcs nb_next
    jsr next_baud               ; konci lda #$34 / sta / rts: Z=0
    bne nb_next

; Blok s inym poradim, nez cakame. Starsi (paska vratena spat) a cudzi pred
; prvym datovym blokom sa preskoci. Novsi znamena, ze ocakavany blok sa
; nenacital: motor stoji, okraj ma farbu chyby a caka sa na START, SELECT
; alebo OPTION (ako QROS). Po vrateni pasky spat sa cita dalej.
nb_other:                       ; C z cpx: 0 = poradie bloku < ocakavane
    bcc nb_next
    jsr data_yet
    bcc nb_next
    jsr motor_off
    lda #ERR_BLOCK              ; len hardver: tien okraja ostava programu
    sta COLBK
nb_key:
    lda CONSOL
    and #7                      ; bity 0-2, stlacena klavesa = 0
    cmp #7
    beq nb_key
    jsr scr_sync                ; okraj spat z tiena
    jsr ser_init                ; motor zapnut; konci lda #$34 / sta / rts: Z=0
    bne nb_next

; data_yet - C=1, ak uz prisiel prvy datovy blok (ocakavany index > 2).
; Dovtedy loader len hlada: preskakuje cudzie bloky (iny index), koncove
; bloky aj sum a nic nehlasi.  Nici: A
data_yet:
    lda exp_lo
    cmp #3
    lda exp_hi
    sbc #0
    rts

nb_header:
    jsr show_name               ; hlavicka - vypiseme nazov programu
    jmp nb_next

; --- kontrola poradia a dlzky bloku (A = typ) -------------------------------
nb_data:
    ldx BUFADR                  ; index od vyssieho bajtu: pri rozdiele je
    cpx exp_hi                  ; C=0, ak je blok starsi nez ocakavany
    bne nb_other
    ldx BUFADR+1
    cpx exp_lo
    bne nb_other

    ldx #128                    ; uplny blok
    cmp #$FC
    beq nb_ok
    ldx BUFADR+130              ; neuplny blok - pocet platnych v poslednom bajte
    beq nb_next
    cpx #129
    bcs nb_next

nb_ok:
    stx bufcnt
    inc exp_lo
    bne nb_prog
    inc exp_hi
nb_prog:
    jsr bump_progress
    jsr scr_sync                ; tiene -> hardver, ako OS VBI
    clc
    rts

;=============================================================================
; read_block - nacita 132 bajtov a overi SIO kontrolny sucet
; Sucet sa pocita uz pocas prijmu, takze v medzere medzi blokmi ostava viac
; casu na spracovanie. Kazde zlyhanie konci za medzerou (IRG), takze dalsi
; pokus zacina presne na zaciatku bloku.
; Vystup: C=0 v poriadku; C=1 timeout alebo zly sucet, A (a Z) = gapcur:
;         blok zacal po medzere (ticho >= TMO_SHORT pred prvym bajtom, alebo
;         medzera najdena v predoslom pokuse), inak sme vbehli do stredu.
;=============================================================================
read_block:
    lda gapnext                 ; medzeru nasiel uz predosly pokus?
    sta gapcur
    lda #0
    sta gapnext
    ldx #TMO_LONG               ; prvy bajt: TMO_LONG x 33 ms
rb_first:
    lda #0                      ; 256 tickov
    jsr sbyte
    bcc rb_start
    dex
    bne rb_first
    inx                         ; po 5,8 s ticha: dalsi bajt je po medzere
    stx gapnext
    txa                         ; A = 1, Z = 0; C = 1 z sbyte
    rts

rb_start:                       ; A = prvy bajt; X = TMO_LONG len ak prisiel hned
    pha
    cpx #TMO_LONG
    bne rb_gap
    lda tmo                     ; cakali sme 256-tmo tickov; 0 = bajt hned
    beq rb_sync
    cmp #257-TMO_SHORT          ; tmo <= 256-TMO_SHORT: cakanie >= TMO_SHORT
    bcs rb_sync
rb_gap:
    lda #1
    sta gapcur
rb_sync:
    lda #0                      ; sucet prvych 131 bajtov
    sta SUM
    ldx #256-132                ; index ide hore k nule
    pla                         ; prvy bajt
    clc
    bcc rb_store                ; C=0 pre sucet

rb_have:                        ; C=0 od adc #0 (cakanie ho nemeni)
    lda SERIN
    ldy #0                      ; vynulovanie a znovuzapnutie zapisovaca IRQ
    sty IRQEN
    ldy #$20
    sty IRQEN
rb_store:
    sta BUFADR+132-256,x
    inx
    beq rb_check                ; A = 132. bajt = kontrolny sucet
    adc SUM                     ; sucet s prenosom; C=0 (adc #0 neprenasa)
    adc #0
    sta SUM
    lda #TMO_SHORT              ; dalsi bajt musi prist hned (sbyte inline)
    sta tmo
rb_wait:
    lda IRQST                   ; bit 5 v nule = prijaty bajt
    and #$20
    beq rb_have
    lda VCOUNT                  ; eor nemeni C (sucet ho potrebuje 0)
    eor vtick
    beq rb_wait
    eor vtick
    sta vtick
    dec tmo
    bne rb_wait
    beq rb_dgap                 ; Z=1: medzera uprostred bloku

rb_check:
    cmp SUM
    bne rb_drain
    clc
    rts

rb_drain:                       ; zly sucet: zvysok bloku zahodime po medzeru
    ldx #0                      ; najviac 256 bajtov
rb_dloop:
    lda #TMO_SHORT
    jsr sbyte
    bcs rb_dgap
    dex
    bne rb_dloop
    beq rb_fail                 ; Z=1: 256 bajtov bez medzery (prud bez pauz)
rb_dgap:
    inc gapnext                 ; medzera najdena: dalsi bajt je po nej
rb_fail:
    lda gapcur
    sec
    rts

;=============================================================================
; sbyte - prijme jeden bajt z POKEY seriovej linky
; Vstup: A = najviac kolko zmien VCOUNT cakat (0 = 256, 33 ms)
; Vystup: A = bajt, C=0.  C=1 = timeout.
; X zachova (read_block v nom drzi poziciu v bloku), nici Y.
;=============================================================================
sbyte:
    sta tmo
sb_wait:
    lda IRQST                   ; bit 5 v nule = prijaty bajt
    and #$20
    beq sb_have
    lda VCOUNT
    cmp vtick
    beq sb_wait
    sta vtick
    dec tmo
    bne sb_wait
    sec
    rts

sb_have:
    lda SERIN
    ldy #0                      ; vynulovanie a znovuzapnutie zapisovaca IRQ
    sty IRQEN
    ldy #$20
    sty IRQEN
    clc
    rts

;=============================================================================
; next_baud - dalsi delic z tabulky (dookola) a pokracuje do ser_init.
; Hlavicka sa na paske posiela dvakrat a pred nou su medzery, takze sa loader
; zosynchronizuje este pred prvym datovym blokom.
; ser_init - POKEY asynchronny prijem rychlostou baudidx, motor zapnut
; Nici: A, X
;=============================================================================
next_baud:
    lda baudidx
    clc
    adc #1
    and #3                      ; 4 polozky
    sta baudidx

ser_init:
    lda #$28                    ; kanaly 3+4 spojene, kanal 3 na 1.79 MHz
    sta AUDCTL
    lda #$A0                    ; ciste tony, hlasitost 0
    sta AUDC3
    sta AUDC4
    ldx baudidx                 ; 0..3
    lda baudtab,x
    sta AUDF3
    lda #0
    sta AUDF4                   ; delic je 8-bitovy
    sta SKCTL                   ; init mod resetuje prijimac (zapis $13 pri
                                ; SKCTL=$13 by nic nespravil), ako OS sio.s
    sta SKRES
    sta IRQEN                   ; IRQEN len tu (druhy zapis by zahodil
    lda #$13                    ; prave prijimany bajt)
    sta SKCTL                   ; asynchronny prijem odznova
    lda #$20
    sta IRQEN
    lda #$34                    ; motor kazety zapnut a COMMAND do L: turbo
    sta PACTL                   ; cesta na DATA IN (ako QROS OS handler)
    sta PBCTL
    rts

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
