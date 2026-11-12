;=============================================================================
; Hlavny kod loadera - bezi na MAIN pod OS ROM
;=============================================================================
main_load:
    .local main, MAIN_ADR

    icl 'parser.asm'            ; chyby, start, parser XEX, kopirovanie, boot obraz, RUN
    icl 'block.asm'             ; bloky z pasky: getbyte, next_block, read_block, POKEY
    icl 'screen.asm'            ; obrazovka: riadok, nazov, percenta, texty chyb

    .endl
MAIN_LEN = * - main_load
    ert MAIN_ADR + [[MAIN_LEN + 255] & $FF00] > [LOADER_HI * 256]  ; kod po strankach do $DFFF
    ert >[BUFADR + 3] <> >[BUFADR + 130]             ; data bloku v jednej stranke
    ert <[BUFADR + 3] > 127                          ; cl_ld: nizky bajt + 128 bez prenosu
    ert BUFADR + 132 > ZPSHAD                        ; buffer pred tienom
    ert VARS_END > BUFADR                            ; premenne pred bufferom
    ert >VARS <> LOADER_LO
