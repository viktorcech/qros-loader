;=============================================================================
; QROS LOADER V2.1, W1K 2026 (AI) - turbo tape loader pre Atari XE/XL
;
; Nacita QROS pasku (132-bajtove bloky, SIO ramce cez POKEY seriovy vstup),
; za behu parsuje Atari binarny format (XEX) a spusti program.
; Pocas nahravania ukazuje nazov programu z hlavicky a percenta.
;
; Loader pracuje v RAM pod OS ROM: na starte skopiruje OS ROM do RAM
; ($C000-$CFFF, $E000-$FFFF) a do kopie zapise upravy QROS OS (qrosos.inc);
; sam bezi v RAM pod FP ROM ($D800-$DFFF). XEX program aj jeho INIT bezia so
; zapnutou ROM ako pod DOSom (kopia QROS OS ostava pod nou), bootovaci obraz s vypnutou
; ROM nad QROS OS (napr. DETURBO ma kazetovy handler C:), FP ROM sa mu obnovi.
; Program moze zabrat $0000-$BFFF okrem vrchu stranky zasobnika, BASIC je vypnuty.
;
; Prekladac: MADS (mads.exe), pozri build.py (preklada z adresara src/)
;   mads qrosload.asm -d:BOOT=1 ... -o:qrosload.bin   ; surovy blob pre boot
;   mads qrosload.asm -d:BOOT=0 ... -o:qrosload.xex   ; spustitelny XEX
; Zdroj: equ.inc (hardver, OS, rozlozenie pamate), stub.asm (boot hlavicka a
; stub), tramp.asm (kod v stranke $01), cdata.asm (texty), main.asm (parser.asm,
; block.asm, screen.asm - kod pod ROM), qrosos.inc (upravy OS pre QROS rezim).
;
; QROS system & SW: Ing. Matus Zubor
; QROS HW ozivenie (2025): Aleister
; Loader: W1K 2026 (AI)
;=============================================================================

    icl 'equ.inc'               ; hardver, OS, rozlozenie pamate, premenne, parametre

    .if BOOT = 0
    opt h+
    .else
    opt h-
    .endif

    org LOADADR

    icl 'stub.asm'              ; boot hlavicka, stub: kopia OS, QROS OS, presun loadera
    icl 'tramp.asm'             ; stranka $01: start boot obrazu, INIT stub, RUN trampolina
    icl 'cdata.asm'             ; konstantne data pod ROM: texty, tabulky chyb
    icl 'sandbox.asm'           ; sablona sandboxu pre INIT (okno vo volnej RAM)
    icl 'main.asm'              ; hlavny kod pod ROM: parser, bloky, obrazovka

; QROS OS data (ostavaju v blobe, stub ich pouzije pred nahravanim)
qrosos:
    icl 'qrosos.inc'

; Dopisatelne parametre na konci blobu (generator ich meni podla pasky):
;   baudiv    na offsete dlzka-4  - POKEY delic prenosovej rychlosti
;   total_blk na offsete dlzka-2  - pocet datovych blokov (nula = bez percent)
; POZOR: label sa nesmie volat DIVISOR - MADS je case-insensitive a prepisal
; by hodnotu z -d:DIVISOR (adresa labelu namiesto delica).
baudiv     dta a(DIVISOR)
total_blk  dta a(0)
blob_end:

;=============================================================================
; XEX zostavenie: adresa spustenia
;=============================================================================
    .if BOOT = 0
    org RUNAD
    dta a(entry)
    .endif
