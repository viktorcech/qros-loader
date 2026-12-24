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
    lsr eof                     ; 1 -> C=1: koncovy blok uz presiel
    bcs gb_ret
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
; neprisli, skusime druhy delic tej istej rychlosti (rychlost 6600/9600 prepina
; rb_speed). Od prveho datoveho bloku sa uz nic nemeni (sum v medzere).
nb_bad:                         ; Z = (gapcur = 0) z read_block (lda pred rts)
    beq nb_next                 ; vbehli sme do stredu bloku
    jsr data_yet
    bcs nb_next
    jsr next_baud               ; Z=0
    bne nb_next

; Blok s inym poradim, nez cakame. Starsi (paska vratena spat) a cudzi pred
; prvym datovym blokom sa preskoci. Novsi znamena, ze ocakavany blok sa
; nenacital: motor stoji, okraj ma farbu chyby a caka sa na START, SELECT
; alebo OPTION (ako QROS). Po vrateni pasky spat sa cita dalej.
nb_other:                       ; C z cpx: 0 = poradie bloku < ocakavane
    bcc nb_next
    jsr data_yet
    bcc nb_next
    jsr cdata.motor_off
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
    ldx rpos                    ; zaciatok bloku prijal uz rb_poll?
    cpx #RPOS0
    bne rb_next
    lda gapnext                 ; medzeru nasiel uz predosly pokus?
    sta gapcur
    sta SKRES                   ; stara chyba ramca prec
    lsr gapnext                 ; 0 / 1 -> 0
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
    pla                         ; prvy bajt
    bit SKSTAT                  ; bit 7 v nule = chyba ramca
    bmi rb_have
; Zla rychlost: prvy bajt bloku je 0 (cislo bloku), takze pri druhej rychlosti
; ma chybu ramca a dolnych 5 bitov nulovych. Pred datami a po medzere sa hned
; prejde na druhu rychlost - rychla paska ma na to len dve hlavicky.
    tay
    and #$1F
    bne rb_same
    lda gapcur
    beq rb_same
    jsr data_yet
    bcc rb_speed
rb_same:
    tya

rb_have:                        ; A = bajt
    jsr rb_store
    beq rb_check                ; A = 132. bajt = kontrolny sucet
rb_next:
    jsr sb_short                ; dalsi bajt musi prist hned
    bcc rb_have
rb_dgap:
    inc gapnext                 ; medzera najdena: dalsi bajt je po nej
rb_fail:
    jsr rb_new
    lda gapcur
    sec
    rts

rb_check:
    cmp SUM
    bne rb_drain
    clc                         ; dalsi blok moze zacat uz pocas parsovania
rb_new:                         ; prijem od zaciatku bloku; C nemeni
    lda #0
    sta SUM
    lda #RPOS0
    sta rpos
    rts

rb_speed:                       ; druha rychlost, jej rychlejsi delic
    lda baudidx
    eor #2
    ora #1
    sta baudidx
    jsr ser_init
    lsr gapcur                  ; 1 -> 0: nb_bad uz rychlost nemeni
rb_drain:                       ; zly sucet: zvysok bloku zahodime po medzeru
    ldx #0                      ; najviac 256 bajtov
rb_dloop:
    jsr sb_short
    bcs rb_dgap
    dex
    bne rb_dloop
    beq rb_fail                 ; 256 bajtov bez medzery (prud bez pauz)

; rb_poll - raz za beh parsera: caka bajt dalsieho bloku? Ide rovno na svoje
; miesto v BUFADR - zaciatok bufra je uz spotrebovany a parser je vzdy vpredu
; (bajt pride najskor 3 ms po konci bloku, dalsie po 1 ms).  Nici: A, X, Y
rb_poll:
    lda IRQST
    and #$20
    bne rs_ret
    jsr sb_have
; rb_store - bajt A do bufra a do suctu.  Vystup: Z=1 blok cely (A = bajt)
rb_store:
    ldx rpos
    sta BUFADR+132-256,x
    inx
    stx rpos
    beq rs_ret
    clc
    adc SUM                     ; sucet s prenosom
    adc #0
    sta SUM
    txa                         ; Z=0
rs_ret:
    rts

;=============================================================================
; sbyte - prijme jeden bajt z POKEY seriovej linky
; Vstup: A = najviac kolko zmien VCOUNT cakat (0 = 256, 33 ms); sb_short caka
;        len po medzeru medzi blokmi (tshort)
; Vystup: A = bajt, C=0.  C=1 = timeout.
; X zachova (read_block v nom ma pocitadlo), nici Y.
;=============================================================================
sb_short:
    lda tshort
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
; next_baud - druhy delic tej istej rychlosti. Prijimac sa neresetuje: na rychlej
; paske uz moze prichadzat prvy bajt dalsieho bloku.  Vystup: A = delic, Z=0
; ser_init - POKEY asynchronny prijem rychlostou baudidx, motor zapnut
; Nici: A, X
;=============================================================================
next_baud:
    lda baudidx
    eor #1
    sta baudidx
set_baud:
    ldx baudidx                 ; 0..3
    lda baudtab,x
    sta AUDF3
    rts

ser_init:
    jsr rb_new
    lda #$28                    ; kanaly 3+4 spojene, kanal 3 na 1.79 MHz
    sta AUDCTL
    lda #$A0                    ; ciste tony, hlasitost 0
    sta AUDC3
    sta AUDC4
    jsr set_baud
    and #9                      ; 6600 (127, 123): 9 -> 4, C=1 -> TMO_FAST+5
    lsr                         ; 9600 (86, 84):   0 -> 0, C=0 -> TMO_FAST
    adc #TMO_FAST
    sta tshort
    ert [POKEY_AUDF_6600 & 9] <> 9
    ert [[POKEY_AUDF_6600-POKEY_STEP_6600] & 9] <> 9
    ert [POKEY_AUDF_9600 & 9] <> 0
    ert [[POKEY_AUDF_9600-POKEY_STEP_9600] & 9] <> 0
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
