/*
 * spark_faceflux - x86-64 SysV, GNU as (AT&T syntax).
 * Scalar SSE2 implementation. All temporaries live in the stack frame,
 * so no heap allocation or external calls are needed. Cell reconstructions
 * are computed on the fly with a sliding window, so memory use does not
 * depend on n.
 *
 * Register use:
 *   r15 = n, r12 = q, r13 = shock, rbx = hybrid, r14 = flux
 *   r11 = current cell c (= face f), r10/r9 = loop/cell index scratch
 *   rax and xmm0 are scratch inside macros.
 */

    .set TINY,     -48
    .set SMD,      -56
    .set SMP,      -64
    .set CVIS,     -72
    .set DENB,     -80
    .set C1312,    -88
    .set FLAT,     -96
    .set ZV,      -104
    .set BETA,    -112
    .set GV,      -120
    .set S0,      -128
    .set S1,      -136
    .set S2,      -144
    .set S3,      -152
    .set S4,      -160
    .set B1,      -168
    .set B2,      -176
    .set B3,      -184
    .set CK1,     -192
    .set CK2,     -200
    .set CK3,     -208
    .set AA1,     -216
    .set AA2,     -224
    .set AA3,     -232
    .set SUMW,    -240
    .set WK1,     -248
    .set WK2,     -256
    .set WK3,     -264
    .set TA,      -272
    .set TB,      -280
    .set TC,      -288
    .set TD,      -296
    .set TE,      -304
    .set TF,      -312
    .set TG,      -320
    .set TH,      -328
    .set RV,      -336
    .set LV,      -344
    .set T1,      -352
    .set T2,      -360
    .set T3,      -368
    .set SLV,     -376
    .set SRV,     -384
    .set QS,      -392
    .set PS,      -400
    .set DS,      -408
    .set NU,      -416
    .set HDEN,    -424
    .set HSRSL,   -432
    .set DV0,     -440
    .set DV1,     -448
    .set DV2,     -456
    .set DV3,     -464
    .set DV4,     -472
    .set QAR,     -480
    .set QAU,     -488
    .set QAV,     -496
    .set QAW,     -504
    .set QAE,     -512
    .set QBR,     -520
    .set QBU,     -528
    .set QBV,     -536
    .set QBW,     -544
    .set QBE,     -552
    /* Face-state blocks: 19 doubles each, field i at base+8*i.
       0 rho,1 u,2 v,3 w,4 p,5 gamma,6 re,7 E,8-12 U0..U4,
       13-17 F0..F4,18 c.  */
    .set LBASE,  -1024      /* left state of face: right[f-1] */
    .set RBASE,  -1200      /* right state of face: left[f]  */
    .set RAB,    -1280      /* right[c] scratch, 7 doubles   */
    .set FFBASE, -1344      /* face flux F, 5 doubles        */

/* ---------------- macros ---------------- */

/* d = a op b */
    .macro BIN op, a, b, d
    movsd \a, %xmm0
    \op \b, %xmm0
    movsd %xmm0, \d
    .endm

/* dst = src */
    .macro MOVX src, dst
    movsd \src, %xmm0
    movsd %xmm0, \dst
    .endm

/* d = min(a,b) */
    .macro MINS a, b, d
    movsd \a, %xmm0
    minsd \b, %xmm0
    movsd %xmm0, \d
    .endm

/* d = max(a,b) */
    .macro MAXS a, b, d
    movsd \a, %xmm0
    maxsd \b, %xmm0
    movsd %xmm0, \d
    .endm

/* d = |a| */
    .macro ABS a, d
    movq \a, %rax
    btr $63, %rax
    movq %rax, \d
    .endm

    .macro SQRTS a, d
    movsd \a, %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, \d
    .endm

/* if (a cond b) goto label ; cond in {a,ae,b,be,e,ne} */
    .macro JCMP a, cond, b, label
    movsd \a, %xmm0
    ucomisd \b, %xmm0
    j\cond \label
    .endm

/* dst = q[cell cr + off][v], immediate v */
    .macro LDQ dst, cr, off, v
    imul $56, \cr, %rax
    movsd (56*(\off+4)+8*\v)(%r12,%rax), %xmm0
    movsd %xmm0, \dst
    .endm

/* dst = q[cell cr + off][vr], register v */
    .macro LDQR dst, cr, off, vr
    imul $56, \cr, %rax
    lea (%rax,\vr,8), %rax
    movsd (56*(\off+4))(%r12,%rax), %xmm0
    movsd %xmm0, \dst
    .endm

/* weights: a_k = d_k*c_k, w_k = a_k / sum */
    .macro WEIGHTS d1, d2, d3
    BIN mulsd, \d1(%rip), CK1(%rbp), AA1(%rbp)
    BIN mulsd, \d2(%rip), CK2(%rbp), AA2(%rbp)
    BIN mulsd, \d3(%rip), CK3(%rbp), AA3(%rbp)
    BIN addsd, AA1(%rbp), AA2(%rbp), SUMW(%rbp)
    BIN addsd, SUMW(%rbp), AA3(%rbp), SUMW(%rbp)
    BIN divsd, AA1(%rbp), SUMW(%rbp), WK1(%rbp)
    BIN divsd, AA2(%rbp), SUMW(%rbp), WK2(%rbp)
    BIN divsd, AA3(%rbp), SUMW(%rbp), WK3(%rbp)
    .endm

/* derived fields of a face block: c, E, U, F */
    .macro DERIV b
    BIN mulsd, (\b+40)(%rbp), (\b+32)(%rbp), TA(%rbp)
    BIN divsd, TA(%rbp), (\b+0)(%rbp), TA(%rbp)
    SQRTS TA(%rbp), (\b+144)(%rbp)
    BIN mulsd, (\b+8)(%rbp), (\b+8)(%rbp), TB(%rbp)
    BIN mulsd, (\b+16)(%rbp), (\b+16)(%rbp), TC(%rbp)
    BIN addsd, TB(%rbp), TC(%rbp), TB(%rbp)
    BIN mulsd, (\b+24)(%rbp), (\b+24)(%rbp), TC(%rbp)
    BIN addsd, TB(%rbp), TC(%rbp), TB(%rbp)
    BIN mulsd, KHALF(%rip), (\b+0)(%rbp), TC(%rbp)
    BIN mulsd, TC(%rbp), TB(%rbp), TC(%rbp)
    BIN addsd, TC(%rbp), (\b+48)(%rbp), (\b+56)(%rbp)
    MOVX (\b+0)(%rbp), (\b+64)(%rbp)
    BIN mulsd, (\b+0)(%rbp), (\b+8)(%rbp), (\b+72)(%rbp)
    BIN mulsd, (\b+0)(%rbp), (\b+16)(%rbp), (\b+80)(%rbp)
    BIN mulsd, (\b+0)(%rbp), (\b+24)(%rbp), (\b+88)(%rbp)
    MOVX (\b+56)(%rbp), (\b+96)(%rbp)
    MOVX (\b+72)(%rbp), (\b+104)(%rbp)
    BIN mulsd, (\b+72)(%rbp), (\b+8)(%rbp), TA(%rbp)
    BIN addsd, TA(%rbp), (\b+32)(%rbp), (\b+112)(%rbp)
    BIN mulsd, (\b+72)(%rbp), (\b+16)(%rbp), (\b+120)(%rbp)
    BIN mulsd, (\b+72)(%rbp), (\b+24)(%rbp), (\b+128)(%rbp)
    BIN addsd, (\b+56)(%rbp), (\b+32)(%rbp), TA(%rbp)
    BIN mulsd, TA(%rbp), (\b+8)(%rbp), (\b+136)(%rbp)
    .endm

/* F_i = F_K_i + S*(Us_i - U_K_i) */
    .macro STARC us, uk, fk, ff, sv
    BIN subsd, \us, \uk, TA(%rbp)
    BIN mulsd, \sv, TA(%rbp), TA(%rbp)
    BIN addsd, \fk, TA(%rbp), \ff
    .endm

/* star-state flux for K block at base b, wave speed sv */
    .macro STAR b, sv
    BIN subsd, \sv, QS(%rbp), DS(%rbp)
    BIN subsd, \sv, (\b+8)(%rbp), TA(%rbp)
    BIN mulsd, (\b+0)(%rbp), TA(%rbp), TB(%rbp)
    BIN divsd, TB(%rbp), DS(%rbp), TB(%rbp)
    BIN mulsd, TB(%rbp), QS(%rbp), TC(%rbp)
    BIN mulsd, (\b+0)(%rbp), (\b+16)(%rbp), TD(%rbp)
    BIN mulsd, TD(%rbp), TA(%rbp), TD(%rbp)
    BIN divsd, TD(%rbp), DS(%rbp), TD(%rbp)
    BIN mulsd, (\b+0)(%rbp), (\b+24)(%rbp), TE(%rbp)
    BIN mulsd, TE(%rbp), TA(%rbp), TE(%rbp)
    BIN divsd, TE(%rbp), DS(%rbp), TE(%rbp)
    BIN mulsd, (\b+56)(%rbp), TA(%rbp), TF(%rbp)
    BIN divsd, TF(%rbp), DS(%rbp), TF(%rbp)
    BIN mulsd, PS(%rbp), QS(%rbp), TG(%rbp)
    BIN mulsd, (\b+32)(%rbp), (\b+8)(%rbp), TH(%rbp)
    BIN subsd, TG(%rbp), TH(%rbp), TG(%rbp)
    BIN divsd, TG(%rbp), DS(%rbp), TG(%rbp)
    BIN addsd, TF(%rbp), TG(%rbp), TF(%rbp)
    STARC TB(%rbp), (\b+64)(%rbp), (\b+104)(%rbp), (FFBASE+0)(%rbp), \sv
    STARC TC(%rbp), (\b+72)(%rbp), (\b+112)(%rbp), (FFBASE+8)(%rbp), \sv
    STARC TD(%rbp), (\b+80)(%rbp), (\b+120)(%rbp), (FFBASE+16)(%rbp), \sv
    STARC TE(%rbp), (\b+88)(%rbp), (\b+128)(%rbp), (FFBASE+24)(%rbp), \sv
    STARC TF(%rbp), (\b+96)(%rbp), (\b+136)(%rbp), (FFBASE+32)(%rbp), \sv
    .endm

/* HLL flux component */
    .macro HLLI fl, fr, ul, ur, ff
    BIN mulsd, SRV(%rbp), \fl, TA(%rbp)
    BIN mulsd, SLV(%rbp), \fr, TB(%rbp)
    BIN subsd, \ur, \ul, TC(%rbp)
    BIN mulsd, HSRSL(%rbp), TC(%rbp), TC(%rbp)
    BIN subsd, TA(%rbp), TB(%rbp), TA(%rbp)
    BIN addsd, TA(%rbp), TC(%rbp), TA(%rbp)
    BIN divsd, TA(%rbp), HDEN(%rbp), \ff
    .endm

/* FF <- F_K of block b */
    .macro COPYF b
    MOVX (\b+104)(%rbp), (FFBASE+0)(%rbp)
    MOVX (\b+112)(%rbp), (FFBASE+8)(%rbp)
    MOVX (\b+120)(%rbp), (FFBASE+16)(%rbp)
    MOVX (\b+128)(%rbp), (FFBASE+24)(%rbp)
    MOVX (\b+136)(%rbp), (FFBASE+32)(%rbp)
    .endm

/* energy of a primitive state: rho*0.5*(u^2+v^2+w^2) + re */
    .macro ECALC rr, uu, vv, ww, ee, oo
    BIN mulsd, \uu, \uu, TD(%rbp)
    BIN mulsd, \vv, \vv, TE(%rbp)
    BIN addsd, TD(%rbp), TE(%rbp), TD(%rbp)
    BIN mulsd, \ww, \ww, TE(%rbp)
    BIN addsd, TD(%rbp), TE(%rbp), TD(%rbp)
    BIN mulsd, \rr, KHALF(%rip), TE(%rbp)
    BIN mulsd, TE(%rbp), TD(%rbp), TD(%rbp)
    BIN addsd, TD(%rbp), \ee, \oo
    .endm

/* flux[5*f+i] = FF_i + nu*DV_i ; rax must hold 5*f */
    .macro STOREF i, ff, dv
    BIN mulsd, NU(%rbp), \dv, TA(%rbp)
    BIN addsd, \ff, TA(%rbp), TA(%rbp)
    movsd TA(%rbp), %xmm0
    movsd %xmm0, 8*\i(%r14,%rax,8)
    .endm

/* zero-flux test on one value: if (x>0 && x<tiny) goto zf */
    .macro CHKZERO x, skip, zf
    JCMP \x, be, KZERO(%rip), \skip
    JCMP \x, b, TINY(%rbp), \zf
\skip:
    .endm

/* ---------------- function ---------------- */

    .text
    .globl spark_faceflux
    .type spark_faceflux, @function
spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $1400, %rsp

    mov %rdi, %r15              /* n */
    mov %rsi, %r12              /* q */
    mov %rdx, %r13              /* shock */
    mov %rcx, %rbx              /* hybrid */
    mov %r8,  %r14              /* flux */

    movsd %xmm0, TINY(%rbp)
    movsd %xmm1, SMD(%rbp)
    movsd %xmm2, SMP(%rbp)
    movsd %xmm3, CVIS(%rbp)

    movsd KC85(%rip), %xmm0
    subsd KC75(%rip), %xmm0
    movsd %xmm0, DENB(%rbp)          /* 0.85 - 0.75 */
    movsd KC13(%rip), %xmm0
    divsd KC12(%rip), %xmm0
    movsd %xmm0, C1312(%rbp)         /* 13/12 */

    mov $-1, %r11                    /* c = -1 */

cell_loop:
    cmp %r15, %r11
    jg all_done

    /* ===== 1. flattening coefficient of cell c ===== */
    movsd KONE(%rip), %xmm0
    movsd %xmm0, FLAT(%rbp)
    xor %r10d, %r10d                 /* t = 0 .. 2, j = c-1+t */
flat_loop:
    lea -1(%r11,%r10), %r9
    LDQ TA(%rbp), %r9, 1, 4          /* p[j+1] */
    LDQ TB(%rbp), %r9, -1, 4         /* p[j-1] */
    BIN subsd, TA(%rbp), TB(%rbp), TA(%rbp)
    ABS TA(%rbp), TA(%rbp)           /* d1 */
    LDQ TB(%rbp), %r9, 2, 4          /* p[j+2] */
    LDQ TC(%rbp), %r9, -2, 4         /* p[j-2] */
    BIN subsd, TB(%rbp), TC(%rbp), TB(%rbp)
    ABS TB(%rbp), TB(%rbp)           /* d2 */
    MAXS TB(%rbp), KE99(%rip), TC(%rbp)
    BIN divsd, TA(%rbp), TC(%rbp), BETA(%rbp)     /* beta */
    LDQ TB(%rbp), %r9, 0, 5          /* gamma[j] */
    LDQ TC(%rbp), %r9, 0, 4          /* p[j] */
    BIN mulsd, TB(%rbp), TC(%rbp), TB(%rbp)
    BIN divsd, TA(%rbp), TB(%rbp), ZV(%rbp)      /* z */
    BIN subsd, KC85(%rip), BETA(%rbp), TA(%rbp)
    BIN divsd, TA(%rbp), DENB(%rbp), TA(%rbp)
    MINS KONE(%rip), TA(%rbp), TA(%rbp)
    MAXS KZERO(%rip), TA(%rbp), GV(%rbp)
    LDQ TB(%rbp), %r9, 1, 1          /* u[j+1] */
    LDQ TC(%rbp), %r9, -1, 1         /* u[j-1] */
    JCMP TB(%rbp), b, TC(%rbp), flat_ult
    MOVX KONE(%rip), GV(%rbp)
    jmp flat_gdone
flat_ult:
    BIN subsd, KC75(%rip), ZV(%rbp), TA(%rbp)
    BIN divsd, TA(%rbp), KHALF(%rip), TA(%rbp)
    MINS KONE(%rip), TA(%rbp), TA(%rbp)
    MAXS GV(%rbp), TA(%rbp), GV(%rbp)
flat_gdone:
    MINS FLAT(%rbp), GV(%rbp), FLAT(%rbp)
    inc %r10
    cmp $3, %r10
    jl flat_loop

    /* ===== 2. WENO5 face reconstruction of cell c ===== */
    xor %r10d, %r10d                 /* k = variable index */
rec_loop:
    mov %r11, %r9
    LDQR S0(%rbp), %r9, -2, %r10
    LDQR S1(%rbp), %r9, -1, %r10
    LDQR S2(%rbp), %r9, 0, %r10
    LDQR S3(%rbp), %r9, 1, %r10
    LDQR S4(%rbp), %r9, 2, %r10

    /* smoothness indicator b1 */
    BIN addsd, S1(%rbp), S1(%rbp), TA(%rbp)          /* 2 s1 */
    BIN subsd, S0(%rbp), TA(%rbp), TB(%rbp)          /* s0 - 2s1 */
    BIN addsd, TB(%rbp), S2(%rbp), TB(%rbp)          /* A1 */
    BIN mulsd, TB(%rbp), TB(%rbp), TB(%rbp)
    BIN mulsd, C1312(%rbp), TB(%rbp), B1(%rbp)
    BIN addsd, TA(%rbp), TA(%rbp), TC(%rbp)          /* 4 s1 */
    BIN subsd, S0(%rbp), TC(%rbp), TD(%rbp)          /* s0 - 4s1 */
    BIN mulsd, KTHREE(%rip), S2(%rbp), TC(%rbp)      /* 3 s2 */
    BIN addsd, TD(%rbp), TC(%rbp), TD(%rbp)          /* Bq1 */
    BIN mulsd, TD(%rbp), TD(%rbp), TD(%rbp)
    BIN mulsd, KQUART(%rip), TD(%rbp), TD(%rbp)
    BIN addsd, B1(%rbp), TD(%rbp), B1(%rbp)

    /* smoothness indicator b2 */
    BIN addsd, S2(%rbp), S2(%rbp), TA(%rbp)          /* 2 s2 */
    BIN subsd, S1(%rbp), TA(%rbp), TB(%rbp)
    BIN addsd, TB(%rbp), S3(%rbp), TB(%rbp)          /* A2 */
    BIN mulsd, TB(%rbp), TB(%rbp), TB(%rbp)
    BIN mulsd, C1312(%rbp), TB(%rbp), B2(%rbp)
    BIN subsd, S1(%rbp), S3(%rbp), TD(%rbp)
    BIN mulsd, TD(%rbp), TD(%rbp), TD(%rbp)
    BIN mulsd, KQUART(%rip), TD(%rbp), TD(%rbp)
    BIN addsd, B2(%rbp), TD(%rbp), B2(%rbp)

    /* smoothness indicator b3 */
    BIN addsd, S3(%rbp), S3(%rbp), TA(%rbp)          /* 2 s3 */
    BIN subsd, S2(%rbp), TA(%rbp), TB(%rbp)
    BIN addsd, TB(%rbp), S4(%rbp), TB(%rbp)          /* A3 */
    BIN mulsd, TB(%rbp), TB(%rbp), TB(%rbp)
    BIN mulsd, C1312(%rbp), TB(%rbp), B3(%rbp)
    BIN addsd, TA(%rbp), TA(%rbp), TA(%rbp)          /* 4 s3 */
    BIN mulsd, KTHREE(%rip), S2(%rbp), TC(%rbp)      /* 3 s2 */
    BIN subsd, TC(%rbp), TA(%rbp), TD(%rbp)
    BIN addsd, TD(%rbp), S4(%rbp), TD(%rbp)          /* Bq3 */
    BIN mulsd, TD(%rbp), TD(%rbp), TD(%rbp)
    BIN mulsd, KQUART(%rip), TD(%rbp), TD(%rbp)
    BIN addsd, B3(%rbp), TD(%rbp), B3(%rbp)

    /* nonlinear weights ck = 1 + tau/(bk + 1e-36) */
    BIN subsd, B1(%rbp), B3(%rbp), TA(%rbp)
    ABS TA(%rbp), TA(%rbp)                           /* tau */
    BIN addsd, B1(%rbp), KE36(%rip), TB(%rbp)
    BIN divsd, TA(%rbp), TB(%rbp), TB(%rbp)
    BIN addsd, KONE(%rip), TB(%rbp), CK1(%rbp)
    BIN addsd, B2(%rbp), KE36(%rip), TB(%rbp)
    BIN divsd, TA(%rbp), TB(%rbp), TB(%rbp)
    BIN addsd, KONE(%rip), TB(%rbp), CK2(%rbp)
    BIN addsd, B3(%rbp), KE36(%rip), TB(%rbp)
    BIN divsd, TA(%rbp), TB(%rbp), TB(%rbp)
    BIN addsd, KONE(%rip), TB(%rbp), CK3(%rbp)

    /* ---- right state value r (d = 0.1, 0.6, 0.3) ---- */
    WEIGHTS KTENTH, KSIXT, KTHIRD
    BIN addsd, S0(%rbp), S0(%rbp), TA(%rbp)          /* 2 s0 */
    BIN mulsd, KSEVEN(%rip), S1(%rbp), TB(%rbp)      /* 7 s1 */
    BIN subsd, TA(%rbp), TB(%rbp), TA(%rbp)
    BIN mulsd, KELEVEN(%rip), S2(%rbp), TB(%rbp)     /* 11 s2 */
    BIN addsd, TA(%rbp), TB(%rbp), TA(%rbp)
    BIN mulsd, WK1(%rbp), TA(%rbp), TA(%rbp)
    BIN divsd, TA(%rbp), KSIX(%rip), T1(%rbp)
    BIN mulsd, KFIVE(%rip), S2(%rbp), TA(%rbp)       /* 5 s2 */
    BIN subsd, KZERO(%rip), S1(%rbp), TB(%rbp)       /* -s1 */
    BIN addsd, TB(%rbp), TA(%rbp), TB(%rbp)
    BIN addsd, S3(%rbp), S3(%rbp), TA(%rbp)          /* 2 s3 */
    BIN addsd, TB(%rbp), TA(%rbp), TB(%rbp)
    BIN mulsd, WK2(%rbp), TB(%rbp), TB(%rbp)
    BIN divsd, TB(%rbp), KSIX(%rip), T2(%rbp)
    BIN addsd, S2(%rbp), S2(%rbp), TA(%rbp)          /* 2 s2 */
    BIN mulsd, KFIVE(%rip), S3(%rbp), TB(%rbp)       /* 5 s3 */
    BIN addsd, TA(%rbp), TB(%rbp), TA(%rbp)
    BIN subsd, TA(%rbp), S4(%rbp), TA(%rbp)
    BIN mulsd, WK3(%rbp), TA(%rbp), TA(%rbp)
    BIN divsd, TA(%rbp), KSIX(%rip), T3(%rbp)
    BIN addsd, T1(%rbp), T2(%rbp), RV(%rbp)
    BIN addsd, RV(%rbp), T3(%rbp), RV(%rbp)

    /* ---- left state value l (d = 0.3, 0.6, 0.1) ---- */
    WEIGHTS KTHIRD, KSIXT, KTENTH
    BIN subsd, KZERO(%rip), S0(%rbp), TB(%rbp)       /* -s0 */
    BIN mulsd, KFIVE(%rip), S1(%rbp), TA(%rbp)       /* 5 s1 */
    BIN addsd, TB(%rbp), TA(%rbp), TB(%rbp)
    BIN addsd, S2(%rbp), S2(%rbp), TA(%rbp)          /* 2 s2 */
    BIN addsd, TB(%rbp), TA(%rbp), TB(%rbp)
    BIN mulsd, WK1(%rbp), TB(%rbp), TB(%rbp)
    BIN divsd, TB(%rbp), KSIX(%rip), T1(%rbp)
    BIN addsd, S1(%rbp), S1(%rbp), TA(%rbp)          /* 2 s1 */
    BIN mulsd, KFIVE(%rip), S2(%rbp), TB(%rbp)       /* 5 s2 */
    BIN addsd, TA(%rbp), TB(%rbp), TA(%rbp)
    BIN subsd, TA(%rbp), S3(%rbp), TB(%rbp)
    BIN mulsd, WK2(%rbp), TB(%rbp), TB(%rbp)
    BIN divsd, TB(%rbp), KSIX(%rip), T2(%rbp)
    BIN mulsd, KELEVEN(%rip), S2(%rbp), TA(%rbp)     /* 11 s2 */
    BIN mulsd, KSEVEN(%rip), S3(%rbp), TB(%rbp)      /* 7 s3 */
    BIN subsd, TA(%rbp), TB(%rbp), TA(%rbp)
    BIN addsd, S4(%rbp), S4(%rbp), TB(%rbp)          /* 2 s4 */
    BIN addsd, TA(%rbp), TB(%rbp), TA(%rbp)
    BIN mulsd, WK3(%rbp), TA(%rbp), TA(%rbp)
    BIN divsd, TA(%rbp), KSIX(%rip), T3(%rbp)
    BIN addsd, T1(%rbp), T2(%rbp), LV(%rbp)
    BIN addsd, LV(%rbp), T3(%rbp), LV(%rbp)

    /* ---- flattening blend ---- */
    BIN subsd, KONE(%rip), FLAT(%rbp), TC(%rbp)      /* 1 - flat */
    BIN mulsd, TC(%rbp), S2(%rbp), TC(%rbp)          /* (1-flat)*s2 */
    BIN mulsd, FLAT(%rbp), RV(%rbp), TD(%rbp)
    BIN addsd, TD(%rbp), TC(%rbp), RV(%rbp)
    BIN mulsd, FLAT(%rbp), LV(%rbp), TD(%rbp)
    BIN addsd, TD(%rbp), TC(%rbp), LV(%rbp)

    /* ---- monotonicity: if (r-s2)*(s2-l) <= 0 then r=l=s2 ---- */
    BIN subsd, RV(%rbp), S2(%rbp), TA(%rbp)
    BIN subsd, S2(%rbp), LV(%rbp), TB(%rbp)
    BIN mulsd, TA(%rbp), TB(%rbp), TA(%rbp)
    JCMP TA(%rbp), be, KZERO(%rip), rec_mono
    jmp rec_mono_done
rec_mono:
    MOVX S2(%rbp), RV(%rbp)
    MOVX S2(%rbp), LV(%rbp)
rec_mono_done:

    /* ---- store: right -> RAB[k], left -> RBASE[k] ---- */
    movsd RV(%rbp), %xmm0
    movsd %xmm0, RAB(%rbp,%r10,8)
    movsd LV(%rbp), %xmm0
    movsd %xmm0, RBASE(%rbp,%r10,8)

    inc %r10
    cmp $7, %r10
    jl rec_loop

    /* ---- positivity clamps on rho (k=0) and p (k=4) ---- */
    MAXS (RAB+0)(%rbp), SMD(%rbp), (RAB+0)(%rbp)
    MAXS (RAB+32)(%rbp), SMP(%rbp), (RAB+32)(%rbp)
    MAXS (RBASE+0)(%rbp), SMD(%rbp), (RBASE+0)(%rbp)
    MAXS (RBASE+32)(%rbp), SMP(%rbp), (RBASE+32)(%rbp)

    /* ===== 3. Riemann flux at face f = c (c >= 0 only) ===== */
    test %r11, %r11
    js post_face

    DERIV LBASE
    DERIV RBASE

    /* zero-flux test */
    CHKZERO (LBASE+0)(%rbp), zc1, zero_flux
    CHKZERO (RBASE+0)(%rbp), zc2, zero_flux
    CHKZERO (LBASE+32)(%rbp), zc3, zero_flux
    CHKZERO (RBASE+32)(%rbp), zc4, zero_flux

    /* SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR) */
    BIN subsd, (LBASE+8)(%rbp), (LBASE+144)(%rbp), TA(%rbp)
    BIN subsd, (RBASE+8)(%rbp), (RBASE+144)(%rbp), TB(%rbp)
    MINS TA(%rbp), TB(%rbp), SLV(%rbp)
    BIN addsd, (LBASE+8)(%rbp), (LBASE+144)(%rbp), TA(%rbp)
    BIN addsd, (RBASE+8)(%rbp), (RBASE+144)(%rbp), TB(%rbp)
    MAXS TA(%rbp), TB(%rbp), SRV(%rbp)
    BIN subsd, SRV(%rbp), SLV(%rbp), HDEN(%rbp)
    BIN mulsd, SRV(%rbp), SLV(%rbp), HSRSL(%rbp)

    /* hybrid HLL switch: shock[f] (cell f-1) or shock[f+1] (cell f) */
    test %rbx, %rbx
    jz noh
    cmpq $0, (%r13,%r11,8)
    jne do_hll
    cmpq $0, 8(%r13,%r11,8)
    jne do_hll
noh:
    /* SL >= 0 -> F_L */
    JCMP SLV(%rbp), ae, KZERO(%rip), take_FL

    /* qs numerator: rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR */
    BIN subsd, SRV(%rbp), (RBASE+8)(%rbp), TA(%rbp)        /* SR-uR */
    BIN mulsd, (RBASE+0)(%rbp), (RBASE+8)(%rbp), TB(%rbp)  /* rhoR*uR */
    BIN mulsd, TB(%rbp), TA(%rbp), TB(%rbp)
    BIN subsd, SLV(%rbp), (LBASE+8)(%rbp), TC(%rbp)        /* SL-uL */
    BIN mulsd, (LBASE+0)(%rbp), (LBASE+8)(%rbp), TD(%rbp)  /* rhoL*uL */
    BIN mulsd, TD(%rbp), TC(%rbp), TD(%rbp)
    BIN subsd, TB(%rbp), TD(%rbp), TB(%rbp)
    BIN addsd, TB(%rbp), (LBASE+32)(%rbp), TB(%rbp)
    BIN subsd, TB(%rbp), (RBASE+32)(%rbp), TB(%rbp)
    /* qs denominator: rhoR*(SR-uR) - rhoL*(SL-uL) */
    BIN mulsd, (RBASE+0)(%rbp), TA(%rbp), TE(%rbp)
    BIN mulsd, (LBASE+0)(%rbp), TC(%rbp), TF(%rbp)
    BIN subsd, TE(%rbp), TF(%rbp), TE(%rbp)
    BIN divsd, TB(%rbp), TE(%rbp), QS(%rbp)                /* qs */
    /* ps = rhoL*(SL-uL)*(qs-uL) + pL */
    BIN mulsd, (LBASE+0)(%rbp), TC(%rbp), TA(%rbp)
    BIN subsd, QS(%rbp), (LBASE+8)(%rbp), TB(%rbp)
    BIN mulsd, TA(%rbp), TB(%rbp), TA(%rbp)
    BIN addsd, TA(%rbp), (LBASE+32)(%rbp), PS(%rbp)

    JCMP QS(%rbp), ae, KZERO(%rip), star_L
    JCMP SRV(%rbp), ae, KZERO(%rip), star_R
    COPYF RBASE
    jmp face_visc
star_L:
    STAR LBASE, SLV(%rbp)
    jmp face_visc
star_R:
    STAR RBASE, SRV(%rbp)
    jmp face_visc
take_FL:
    COPYF LBASE
    jmp face_visc
take_FR:
    COPYF RBASE
    jmp face_visc

do_hll:
    JCMP SLV(%rbp), a, KZERO(%rip), take_FL
    JCMP SRV(%rbp), b, KZERO(%rip), take_FR
    HLLI (LBASE+104)(%rbp), (RBASE+104)(%rbp), (LBASE+64)(%rbp), (RBASE+64)(%rbp), (FFBASE+0)(%rbp)
    HLLI (LBASE+112)(%rbp), (RBASE+112)(%rbp), (LBASE+72)(%rbp), (RBASE+72)(%rbp), (FFBASE+8)(%rbp)
    HLLI (LBASE+120)(%rbp), (RBASE+120)(%rbp), (LBASE+80)(%rbp), (RBASE+80)(%rbp), (FFBASE+16)(%rbp)
    HLLI (LBASE+128)(%rbp), (RBASE+128)(%rbp), (LBASE+88)(%rbp), (RBASE+88)(%rbp), (FFBASE+24)(%rbp)
    HLLI (LBASE+136)(%rbp), (RBASE+136)(%rbp), (LBASE+96)(%rbp), (RBASE+96)(%rbp), (FFBASE+32)(%rbp)
    jmp face_visc

zero_flux:
    MOVX KZERO(%rip), (FFBASE+0)(%rbp)
    MOVX KZERO(%rip), (FFBASE+8)(%rbp)
    MOVX KZERO(%rip), (FFBASE+16)(%rbp)
    MOVX KZERO(%rip), (FFBASE+24)(%rbp)
    MOVX KZERO(%rip), (FFBASE+32)(%rbp)

    /* ===== 4. artificial viscosity and store ===== */
face_visc:
    LDQ QAR(%rbp), %r11, -1, 0
    LDQ QAU(%rbp), %r11, -1, 1
    LDQ QAV(%rbp), %r11, -1, 2
    LDQ QAW(%rbp), %r11, -1, 3
    LDQ QAE(%rbp), %r11, -1, 6
    LDQ QBR(%rbp), %r11, 0, 0
    LDQ QBU(%rbp), %r11, 0, 1
    LDQ QBV(%rbp), %r11, 0, 2
    LDQ QBW(%rbp), %r11, 0, 3
    LDQ QBE(%rbp), %r11, 0, 6

    /* nu = cvisc * max(uA - uB, 0) */
    BIN subsd, QAU(%rbp), QBU(%rbp), TA(%rbp)
    MAXS TA(%rbp), KZERO(%rip), TA(%rbp)
    BIN mulsd, CVIS(%rbp), TA(%rbp), NU(%rbp)

    /* DV = C_A - C_B */
    BIN subsd, QAR(%rbp), QBR(%rbp), DV0(%rbp)
    BIN mulsd, QAR(%rbp), QAU(%rbp), TA(%rbp)
    BIN mulsd, QBR(%rbp), QBU(%rbp), TB(%rbp)
    BIN subsd, TA(%rbp), TB(%rbp), DV1(%rbp)
    BIN mulsd, QAR(%rbp), QAV(%rbp), TA(%rbp)
    BIN mulsd, QBR(%rbp), QBV(%rbp), TB(%rbp)
    BIN subsd, TA(%rbp), TB(%rbp), DV2(%rbp)
    BIN mulsd, QAR(%rbp), QAW(%rbp), TA(%rbp)
    BIN mulsd, QBR(%rbp), QBW(%rbp), TB(%rbp)
    BIN subsd, TA(%rbp), TB(%rbp), DV3(%rbp)
    ECALC QAR(%rbp), QAU(%rbp), QAV(%rbp), QAW(%rbp), QAE(%rbp), TA(%rbp)
    ECALC QBR(%rbp), QBU(%rbp), QBV(%rbp), QBW(%rbp), QBE(%rbp), TB(%rbp)
    BIN subsd, TA(%rbp), TB(%rbp), DV4(%rbp)

    /* flux[5f+i] = FF_i + nu*DV_i */
    lea (%r11,%r11,4), %rax          /* rax = 5f */
    STOREF 0, (FFBASE+0)(%rbp), DV0(%rbp)
    STOREF 1, (FFBASE+8)(%rbp), DV1(%rbp)
    STOREF 2, (FFBASE+16)(%rbp), DV2(%rbp)
    STOREF 3, (FFBASE+24)(%rbp), DV3(%rbp)
    STOREF 4, (FFBASE+32)(%rbp), DV4(%rbp)

    /* ===== 5. shift right[c] -> left-face slot for next face ===== */
post_face:
    xor %r10d, %r10d
cp_loop:
    movsd RAB(%rbp,%r10,8), %xmm0
    movsd %xmm0, LBASE(%rbp,%r10,8)
    inc %r10
    cmp $7, %r10
    jl cp_loop

    inc %r11
    jmp cell_loop

all_done:
    lea -40(%rbp), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size spark_faceflux, .-spark_faceflux

/* ---------------- constants ---------------- */
    .section .rodata
    .align 8
KZERO:   .double 0.0
KONE:    .double 1.0
KTHREE:  .double 3.0
KFIVE:   .double 5.0
KSIX:    .double 6.0
KSEVEN:  .double 7.0
KELEVEN: .double 11.0
KQUART:  .double 0.25
KHALF:   .double 0.5
KTENTH:  .double 0.1
KSIXT:   .double 0.6
KTHIRD:  .double 0.3
KE36:    .double 1e-36
KE99:    .double 1e-99
KC85:    .double 0.85
KC75:    .double 0.75
KC13:    .double 13.0
KC12:    .double 12.0

    .section .note.GNU-stack,"",@progbits
