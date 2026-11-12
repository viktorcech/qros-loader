;=============================================================================
; Konstantne data pod ROM (stub ich skopiruje na CDATA): texty a tabulky chyb
;=============================================================================
cdata_load:
    .local cdata, CDATA_ADR
label_txt   dta d'QROS LOADER V2.1, W1K 2026 (AI)'
label_end
cnt_txt     dta d'BLOK'
cnt_end
err_col     dta ERR_SYNC, ERR_BLOCK, ERR_NORUN, ERR_COLL
err_msg     dta main.msg_sync-main.msgs, main.msg_block-main.msgs
            dta main.msg_norun-main.msgs, main.msg_coll-main.msgs
    .endl
cdata_len = * - cdata_load
    ert cdata_len > 128
    ert CDATA_ADR + cdata_len > ZPSHAD              ; data sa zmestia pred tien
