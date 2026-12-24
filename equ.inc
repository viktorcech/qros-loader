; ---- POKEY -----------------------------------------------------------------
AUDF3   = $D204                 ; delic seriovej rychlosti (nizky bajt)
AUDC3   = $D205
AUDF4   = $D206                 ; delic (vysoky bajt)
AUDC4   = $D207
AUDCTL  = $D208
SKRES   = $D20A                 ; reset stavu seriovej linky (zapis)
SERIN   = $D20D                 ; prijaty bajt
IRQEN   = $D20E                 ; povolenie IRQ (zapis)
IRQST   = $D20E                 ; stav IRQ (citanie, aktivne v nule)
SKCTL   = $D20F
SKSTAT  = $D20F                 ; stav seriovej linky a klavesnice (citanie)

; ---- ostatny HW ------------------------------------------------------------
DMACTL  = $D400                 ; riadenie DMA
DLISTL  = $D402                 ; adresa display listu
DLISTH  = $D403
CHBASE  = $D409                 ; sada znakov
COLPM0  = $D012                 ; COLPM0-3, COLPF0-3, COLBK: 9 registrov za sebou
COLBK   = $D01A                 ; okraj (indikacia chyby)
CONSOL  = $D01F                 ; START, SELECT, OPTION: bity 0-2, stlacena = 0
PRIOR   = $D01B
PACTL   = $D302                 ; motor kazety: $34 = zapnuty, $3C = vypnuty
PBCTL   = $D303                 ; SIO COMMAND (pin 7): $34 = L, $3C = H; turbo
                                ; interfejs (74LS157) pusti data na DATA IN len v L
PORTB   = $D301                 ; bit 0 = ROM OS, bit 1 = BASIC (1 = vypnute)
NMIEN   = $D40E
VCOUNT  = $D40B                 ; riadok obrazu / 2 (meni sa kazdych 128 us)

; ---- OS premenne -----------------------------------------------------------
CASINI  = $0002                 ; init vektor bootovacieho obrazu
RAMLO   = $0004                 ; OS: adresa zavadzaca (load+6) pri boote
DOSVEC  = $000A
POKMSK  = $0010                 ; tienovy register IRQEN
DFLAGS  = $0240                 ; boot hlavicka: priznaky, pocet zaznamov, load
DBSECT  = $0241
BOOTAD  = $0242
SDMCTL  = $022F                 ; tiene, ktore OS VBI kopiruje do hardveru:
SDLSTL  = $0230                 ; display list
SDLSTH  = $0231
GPRIOR  = $026F
PCOLR0  = $02C0                 ; PCOLR0-3, COLOR0-4 (9 bajtov za sebou)
COLOR1  = $02C5
COLOR2  = $02C6
RUNAD   = $02E0                 ; adresa spustenia programu
INITAD  = $02E2                 ; adresa inicializacie segmentu
CHBAS   = $02F4

; ---- nulta stranka (volne bajty $CB-$D1 na XL/XE) --------------------------
; Zapisy programu do nultej stranky idu do tiena ZPSHAD, takze tieto bajty
; segment neprepise; skutocna nulta stranka dostane tien pred INIT a RUN.
DPAGE   = $CD                   ; stranka ciela segmentu
SEGCNT  = $CE                   ; -(zostavajuca dlzka segmentu), ide hore k 0
DSTY    = $D0                   ; nizky bajt ciela medzi behmi kopirovania
SUM     = $D1                   ; kontrolny sucet prijimaneho bloku
QSRC    = $CB                   ; stub: zdroj behu qrosos (2 B)
QDST    = $CD                   ; stub: ciel behu (2 B)

; ---- RAM pod OS ROM (loader v kopii FP ROM $D800-$DFFF) --------------------
LOADER_LO = $D8                 ; stranky loadera: chranene pred zapisom
LOADER_HI = $E0                 ; (prva stranka za nimi)
VARS    = $D800                 ; premenne a riadok obrazovky (mimo blobu)
BUFADR  = VARS_END              ; 132-bajtovy blok hned za premennymi
CDATA_ADR = BUFADR+132          ; konstantne data (texty, tabulky) za blokom
ZPSHAD  = $D900                 ; tien nultej stranky (cela stranka)
MAIN_ADR = $DA00                ; hlavny kod loadera, po stranky do $DFFF
SBX_ADR = $E200                 ; sablona sandboxu (sandbox.asm) v kopii OS: znaky $40-$5F
TRAMP_ADR = $0100               ; dno stranky zasobnika: start boot obrazu (len pri RUN)
TTOP_ADR  = $01BE               ; vrch: INIT stub a RUN trampolina, zasobnik pod nimi
PG1_END   = TTOP_ADR-8          ; program smie pisat do $0100 az PG1_END-1 (dekoder v
                                ; zasobniku); vyssie je zivy zasobnik

;---- premenne (v RAM pod ROM, nie su v blobe) ------------------------------
exp_lo     = VARS+0             ; ocakavany index dalsieho bloku
tmo        = VARS+1             ; kolko zmien VCOUNT este cakat na bajt
vtick      = VARS+2             ; posledna videna hodnota VCOUNT
zvars      = VARS+3             ; --- nulovane pri starte ---
bufpos     = zvars+0            ; pozicia v datovej casti bloku
bufcnt     = zvars+1            ; pocet platnych bajtov v bloku
exp_hi     = zvars+2
name_shown = zvars+3
pct        = zvars+4
acc        = zvars+5            ; akumulator percent (2 B)
baudidx    = zvars+7            ; index skusanej rychlosti v baudtab (0..3)
baudtab    = zvars+8            ; styri skusane POKEY delice (AUDF3; AUDF4 = 0)
cdig       = zvars+12           ; desiatkove pocitadlo nacitanych blokov (4 B)
totblk     = zvars+16           ; pocet blokov pasky z konca blobu (2 B)
bootimg    = zvars+18           ; bootimg != 0: nahrava sa bootovaci obraz
gapcur     = zvars+19           ; gapcur/gapnext: tento/dalsi blok zacal po medzere
gapnext    = zvars+20
hipage     = zvars+21           ; najvyssia stranka pod $BC nahrana segmentom: nad nou
winpg      = zvars+22           ; je okno pre INIT (sandbox.asm): stranka okna, 0 = nie je
pflag      = zvars+23           ; != 0: data programu z $D800-$DFFF cakaju v okne na RUN
rpos       = zvars+24           ; pozicia prijmu v bufri: RPOS0..255, 0 = blok cely
tshort     = zvars+25           ; ticho medzi blokmi v tikoch: TMO_FAST (9600) alebo TMO_FAST+5 (6600)
eof        = zvars+26           ; 1 = koncovy blok uz presiel (main.do_init)
zvars_end  = zvars+27
scrline    = zvars_end          ; textovy riadok (40 B)
VARS_END   = scrline+40

; ---- parametre z prikazoveho riadku (-d:) ----------------------------------
; BOOT    = 1 -> bootovaci blob pre pasku, 0 -> samostatny XEX
; LOADADR = adresa nahrania blobu (po starte patri programu): paska $0700
;           (OS boot), XEX $4000 - zavadzace (SIO2SD, SIDE, DOS) ziju v
;           $0700-$3FFF a subor nahrany cez ne ich nesmie prepisat
; DIVISOR = POKEY delic:  baud = takt / (2 * (DIVISOR + 7))
;           127 -> 6617 baud PAL (rezim "6600"),  86 -> 9535 baud PAL

POKEY_AUDF_6600 = 127           ; delic pre rezim 6600 (6617 baud PAL)
POKEY_AUDF_9600 = 86            ; delic pre rezim 9600 (9535 baud PAL)
POKEY_STEP_6600 = 4             ; druhy pokus: 123 (6826 baud)
POKEY_STEP_9600 = 2             ; druhy pokus: 84 (9745 baud)

; Casove limity sa meraju zmenami VCOUNT (128 us), nie cyklami CPU, takze
; platia aj na akceleratore. Uprostred bloku idu bajty tesne za sebou; ticho
; aspon tshort tikov je medzera medzi blokmi (IRG) - na nej sa prijem znova
; zarovna na zaciatok bloku. Limit lezi medzi stratenym bajtom a prvym bajtom
; po medzere 2 ms: pri 9600 je to 16 a 23 tikov (20), pri 6600 24 a 27 (25).
TMO_FAST  = 20                  ; 9600; pre 6600 prida ser_init 5
TMO_EOF   = 32                  ; 4,1 ms: koncovy blok po medzere 2 ms uz ide
TMO_SHORT = 40                  ; 5,1 ms cakania na prvy bajt = blok zacal po medzere
RPOS0     = 256-132             ; index prijmu ide hore k nule
TMO_LONG  = 176                 ; x 256 zmien = 5,8 s pre prvy bajt bloku

DMA_ON  = $22                   ; DMACTL: normalna sirka + display list (ako OS)

NAMECOL = 0                     ; stlpec nazvu programu na 1. riadku
PCTCOL  = 36                    ; stlpec percent
CNTCOL  = PCTCOL-5              ; text "BLOK" pred pocitadlom (bez total_blk)

; Chybove farby pozadia
ERR_SYNC  = $34                 ; cervena  - data nie su v binarnom (DOS) formate
ERR_BLOCK = $24                 ; oranzova - blok sa nenacital: vratit pasku, START
ERR_NORUN = $B4                 ; zelena   - chyba RUN adresa ($02E0)
ERR_COLL  = $84                 ; modra    - program prepisuje loader
