/* ------------------------------------------------------------------ */
/* spark_faceflux                                                      */
/*                                                                     */
/* WENO5 reconstruction with pressure/velocity flattening, HLLC        */
/* Riemann flux, optional hybrid (HLL) mode near shocks flagged by     */
/* the shock array, and an artificial-viscosity flux correction.       */
/*                                                                     */
/* GNU as, AT&T syntax, System V AMD64 ABI.  Uses SSE2/AVX (256-bit),  */
/* no AVX-512, no external calls.                                      */
/*                                                                     */
/* Args: n=rdi, q=rsi, shock=rdx, hybrid=rcx, tiny=xmm0,                */
/*       smalldens=xmm1, smallpres=xmm2, cvisc=xmm3, flux=r8           */
/* ------------------------------------------------------------------ */

    .section .rodata
    .p2align 5
LC_THD:                          /*  1/3   */
    .double 0.33333333333333331, 0.33333333333333331
    .double 0.33333333333333331, 0.33333333333333331
LC_M76:                          /* -7/6   */
    .double -1.1666666666666667, -1.1666666666666667
    .double -1.1666666666666667, -1.1666666666666667
LC_E116:                         /* 11/6   */
    .double 1.8333333333333333, 1.8333333333333333
    .double 1.8333333333333333, 1.8333333333333333
LC_M16:                          /* -1/6   */
    .double -0.16666666666666666, -0.16666666666666666
    .double -0.16666666666666666, -0.16666666666666666
LC_E56:                          /*  5/6   */
    .double 0.83333333333333337, 0.83333333333333337
    .double 0.83333333333333337, 0.83333333333333337
LC_H13:                          /* 13/12  */
    .double 1.0833333333333333, 1.0833333333333333
    .double 1.0833333333333333, 1.0833333333333333
LC_Q4:                           /* 1/4    */
    .double 0.25, 0.25, 0.25, 0.25
LC_2:
    .double 2.0, 2.0, 2.0, 2.0
LC_3:
    .double 3.0, 3.0, 3.0, 3.0
LC_4:
    .double 4.0, 4.0, 4.0, 4.0
LC_E36:
    .double 1e-36, 1e-36, 1e-36, 1e-36
LC_G1P:
    .double 0.1, 0.1, 0.1, 0.1
LC_G2P:
    .double 0.6, 0.6, 0.6, 0.6
LC_G3P:
    .double 0.3, 0.3, 0.3, 0.3
LC_G1M:
    .double 0.3, 0.3, 0.3, 0.3
LC_G2M:
    .double 0.6, 0.6, 0.6, 0.6
LC_G3M:
    .double 0.1, 0.1, 0.1, 0.1
LC_ONE:
    .double 1.0, 1.0, 1.0, 1.0
LC_ZERO:
    .double 0.0, 0.0, 0.0, 0.0
LC_ABS:                          /* absolute-value mask, per lane */
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 4
ABSX:                            /* 128-bit abs mask for scalar use */
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
S_ETA:                           /* 1e-99 */
    .double 1e-99
S_085:
    .double 0.85
S_075:
    .double 0.75
S_P1:                            /* 0.85-0.75 */
    .double 0.1
S_HALF:
    .double 0.5

    .text
/* ---------------- stack-frame offsets ------------------------------ */
    .equ SVT,   0                /* saved tiny            */
    .equ SVD,   8                /* saved smalldens       */
    .equ SVP,   16               /* saved smallpres       */
    .equ SVC,   24               /* saved cvisc           */
    .equ FLS,   32               /* f_{f-1} blend         */
    .equ FRS,   40               /* f_f     blend         */
    .equ FTD,   48               /* f~_{f-2..f+1} (4 dbl) */
    .equ BUFL,  80               /* left  cell: q+ [7], pad, q- [7], pad */
    .equ BUFR,  208              /* right cell: same layout */
    .equ FRL,   336              /* F_L (5 dbl)           */
    .equ FRR,   384              /* F_R (5 dbl)           */
    .equ ELs,   432
    .equ ERs,   440
    .equ SLs,   448
    .equ SRs,   456
    .equ QSTs,  464              /* q*                    */
    .equ NLs,   472              /* N_L                   */
    .equ NRs,   480              /* N_R                   */
    .equ RLs,   488              /* clamped rho_L         */
    .equ PLs,   496              /* clamped p_L           */
    .equ RRs,   504              /* clamped rho_R         */
    .equ PRs,   512              /* clamped p_R           */
    .equ FRB,   520              /* final flux (5 dbl)    */
    .equ FRAME, 576

/* ---------------- flattening macro --------------------------------- */
/* \AO = displacement of &q[7*(j+4)+4] (pressure of cell j) from rsi;  */
/* \DEST = destination slot for f~_j.  Clobbers xmm0..xmm5.            */
    .macro FLATT AO, DEST
    vmovsd  xmm0, [rsi + \AO + 56]        /* p_{j+1} */
    vsubsd  xmm0, xmm0, [rsi + \AO - 56]  /* - p_{j-1} */
    vandpd  xmm0, xmm0, [rip+ABSX]        /* Delta p_j */
    vmovapd xmm1, xmm0                    /* keep Delta p_j */
    vmovsd  xmm2, [rsi + \AO + 112]       /* p_{j+2} */
    vsubsd  xmm2, xmm2, [rsi + \AO - 112] /* - p_{j-2} */
    vandpd  xmm2, xmm2, [rip+ABSX]
    vmaxsd  xmm2, xmm2, [rip+S_ETA]
    vdivsd  xmm0, xmm0, xmm2              /* b_j */
    vmovsd  xmm2, [rip+S_085]
    vsubsd  xmm2, xmm2, xmm0
    vdivsd  xmm2, xmm2, [rip+S_P1]
    vminsd  xmm2, xmm2, [rip+LC_ONE]
    vmaxsd  xmm2, xmm2, [rip+LC_ZERO]     /* a_j */
    vmovsd  xmm3, [rsi + \AO + 8]         /* gamma_j */
    vmovsd  xmm4, [rsi + \AO]             /* p_j */
    vmulsd  xmm3, xmm3, xmm4              /* gamma_j p_j */
    vdivsd  xmm4, xmm1, xmm3              /* Z_j */
    vmovsd  xmm3, [rip+S_075]
    vsubsd  xmm3, xmm3, xmm4
    vdivsd  xmm3, xmm3, [rip+S_HALF]
    vminsd  xmm3, xmm3, [rip+LC_ONE]
    vmaxsd  xmm2, xmm2, xmm3              /* f~_j (velocity-compressible part) */
    vmovsd  xmm5, [rsi + \AO + 32]        /* u_{j+1} */
    vcomisd xmm5, [rsi + \AO - 80]        /* vs u_{j-1} */
    jb 9f
    vmovsd  xmm2, [rip+LC_ONE]            /* u_{j+1} >= u_{j-1} -> 1.0 */
9:
    vmovsd  [rsp + \DEST], xmm2
    .endm

/* ---------------- WENO reconstruction macro ------------------------ */
/* \BASE = displacement of &q[7*(C+2)+vb] from rsi (leftmost stencil    */
/* cell), \BUF = stack slot of 16-double cell buffer (q+ at +0,         */
/* q- at +64), \FBL = stack slot holding f_C.  Clobbers ymm0..ymm15.    */
    .macro WENO BASE, BUF, FBL
    vmovupd ymm0, [rsi + \BASE]
    vmovupd ymm1, [rsi + \BASE + 56]
    vmovupd ymm2, [rsi + \BASE + 112]     /* ymm2 = q_0 (kept) */
    vmovupd ymm3, [rsi + \BASE + 168]
    vmovupd ymm4, [rsi + \BASE + 224]
    /* P1 -> ymm5 */
    vmulpd  ymm5, ymm0, [rip+LC_THD]
    vmulpd  ymm6, ymm1, [rip+LC_M76]
    vaddpd  ymm5, ymm5, ymm6
    vmulpd  ymm6, ymm2, [rip+LC_E116]
    vaddpd  ymm5, ymm5, ymm6
    /* P2 -> ymm6 */
    vmulpd  ymm6, ymm1, [rip+LC_M16]
    vmulpd  ymm7, ymm2, [rip+LC_E56]
    vaddpd  ymm6, ymm6, ymm7
    vmulpd  ymm7, ymm3, [rip+LC_THD]
    vaddpd  ymm6, ymm6, ymm7
    /* P3 -> ymm7 */
    vmulpd  ymm7, ymm2, [rip+LC_THD]
    vmulpd  ymm8, ymm3, [rip+LC_E56]
    vaddpd  ymm7, ymm7, ymm8
    vmulpd  ymm8, ymm4, [rip+LC_M16]
    vaddpd  ymm7, ymm7, ymm8
    /* M1 -> ymm8 */
    vmulpd  ymm8, ymm0, [rip+LC_M16]
    vmulpd  ymm9, ymm1, [rip+LC_E56]
    vaddpd  ymm8, ymm8, ymm9
    vmulpd  ymm9, ymm2, [rip+LC_THD]
    vaddpd  ymm8, ymm8, ymm9
    /* M2 -> ymm9 */
    vmulpd  ymm9, ymm1, [rip+LC_THD]
    vmulpd  ymm10, ymm2, [rip+LC_E56]
    vaddpd  ymm9, ymm9, ymm10
    vmulpd  ymm10, ymm3, [rip+LC_M16]
    vaddpd  ymm9, ymm9, ymm10
    /* M3 -> ymm10 */
    vmulpd  ymm10, ymm2, [rip+LC_E116]
    vmulpd  ymm11, ymm3, [rip+LC_M76]
    vaddpd  ymm10, ymm10, ymm11
    vmulpd  ymm11, ymm4, [rip+LC_THD]
    vaddpd  ymm10, ymm10, ymm11
    /* beta1 -> ymm0 */
    vmulpd  ymm11, ymm1, [rip+LC_2]
    vsubpd  ymm12, ymm0, ymm11
    vaddpd  ymm12, ymm12, ymm2            /* s1 */
    vmulpd  ymm11, ymm1, [rip+LC_4]
    vsubpd  ymm13, ymm0, ymm11
    vmulpd  ymm11, ymm2, [rip+LC_3]
    vaddpd  ymm13, ymm13, ymm11           /* t1 */
    vmulpd  ymm12, ymm12, ymm12
    vmulpd  ymm13, ymm13, ymm13
    vmulpd  ymm13, ymm13, [rip+LC_Q4]
    vmulpd  ymm12, ymm12, [rip+LC_H13]
    vaddpd  ymm0, ymm12, ymm13
    /* beta2 -> ymm1 */
    vmulpd  ymm11, ymm2, [rip+LC_2]
    vsubpd  ymm12, ymm1, ymm11
    vaddpd  ymm12, ymm12, ymm3            /* s2 */
    vsubpd  ymm11, ymm1, ymm3             /* t2 */
    vmulpd  ymm12, ymm12, ymm12
    vmulpd  ymm11, ymm11, ymm11
    vmulpd  ymm11, ymm11, [rip+LC_Q4]
    vmulpd  ymm12, ymm12, [rip+LC_H13]
    vaddpd  ymm1, ymm12, ymm11
    /* beta3 -> ymm3 */
    vmulpd  ymm11, ymm3, [rip+LC_2]
    vsubpd  ymm12, ymm2, ymm11
    vaddpd  ymm12, ymm12, ymm4            /* s3 */
    vmulpd  ymm11, ymm2, [rip+LC_3]
    vmulpd  ymm13, ymm3, [rip+LC_4]
    vsubpd  ymm11, ymm11, ymm13
    vaddpd  ymm11, ymm11, ymm4            /* t3 */
    vmulpd  ymm12, ymm12, ymm12
    vmulpd  ymm11, ymm11, ymm11
    vmulpd  ymm11, ymm11, [rip+LC_Q4]
    vmulpd  ymm12, ymm12, [rip+LC_H13]
    vaddpd  ymm3, ymm12, ymm11
    /* tau5 -> ymm4 (ymm2 = q_0 preserved) */
    vsubpd  ymm4, ymm0, ymm3
    vandpd  ymm4, ymm4, [rip+LC_ABS]
    /* alpha+/omega+ -> ymm11..13, valP -> ymm15 */
    vaddpd  ymm11, ymm0, [rip+LC_E36]
    vdivpd  ymm11, ymm4, ymm11
    vaddpd  ymm11, ymm11, [rip+LC_ONE]
    vmulpd  ymm11, ymm11, [rip+LC_G1P]
    vaddpd  ymm12, ymm1, [rip+LC_E36]
    vdivpd  ymm12, ymm4, ymm12
    vaddpd  ymm12, ymm12, [rip+LC_ONE]
    vmulpd  ymm12, ymm12, [rip+LC_G2P]
    vaddpd  ymm13, ymm3, [rip+LC_E36]
    vdivpd  ymm13, ymm4, ymm13
    vaddpd  ymm13, ymm13, [rip+LC_ONE]
    vmulpd  ymm13, ymm13, [rip+LC_G3P]
    vaddpd  ymm14, ymm11, ymm12
    vaddpd  ymm14, ymm14, ymm13
    vdivpd  ymm11, ymm11, ymm14
    vdivpd  ymm12, ymm12, ymm14
    vdivpd  ymm13, ymm13, ymm14
    vmulpd  ymm15, ymm11, ymm5
    vmulpd  ymm14, ymm12, ymm6
    vaddpd  ymm15, ymm15, ymm14
    vmulpd  ymm14, ymm13, ymm7
    vaddpd  ymm15, ymm15, ymm14
    /* blend with f_C -> qplus (ymm15) */
    vbroadcastsd ymm5, [rsp + \FBL]
    vbroadcastsd ymm6, [rip+LC_ONE]
    vsubpd  ymm6, ymm6, ymm5              /* 1 - f */
    vmulpd  ymm7, ymm6, ymm2              /* (1-f) q0 */
    vmulpd  ymm15, ymm5, ymm15            /* f * valP */
    vaddpd  ymm15, ymm15, ymm7
    /* alpha-/omega- -> ymm11..13, valM -> ymm14 */
    vaddpd  ymm11, ymm0, [rip+LC_E36]
    vdivpd  ymm11, ymm4, ymm11
    vaddpd  ymm11, ymm11, [rip+LC_ONE]
    vmulpd  ymm11, ymm11, [rip+LC_G1M]
    vaddpd  ymm12, ymm1, [rip+LC_E36]
    vdivpd  ymm12, ymm4, ymm12
    vaddpd  ymm12, ymm12, [rip+LC_ONE]
    vmulpd  ymm12, ymm12, [rip+LC_G2M]
    vaddpd  ymm13, ymm3, [rip+LC_E36]
    vdivpd  ymm13, ymm4, ymm13
    vaddpd  ymm13, ymm13, [rip+LC_ONE]
    vmulpd  ymm13, ymm13, [rip+LC_G3M]
    vaddpd  ymm14, ymm11, ymm12
    vaddpd  ymm14, ymm14, ymm13
    vdivpd  ymm11, ymm11, ymm14
    vdivpd  ymm12, ymm12, ymm14
    vdivpd  ymm13, ymm13, ymm14
    vmulpd  ymm14, ymm11, ymm8
    vmulpd  ymm7, ymm12, ymm9
    vaddpd  ymm14, ymm14, ymm7
    vmulpd  ymm7, ymm13, ymm10
    vaddpd  ymm14, ymm14, ymm7
    /* blend with f_C -> qminus (ymm14) */
    vmulpd  ymm7, ymm6, ymm2
    vmulpd  ymm14, ymm5, ymm14
    vaddpd  ymm14, ymm14, ymm7
    /* limiter: if (q+ - q0)(q0 - q-) <= 0 -> both q0 */
    vsubpd  ymm11, ymm15, ymm2
    vsubpd  ymm12, ymm2, ymm14
    vmulpd  ymm11, ymm11, ymm12
    vcmppd  ymm11, ymm11, [rip+LC_ZERO], 2    /* _CMP_LE_OS */
    vblendvpd ymm15, ymm15, ymm2, ymm11
    vblendvpd ymm14, ymm14, ymm2, ymm11
    vmovupd [rsp + \BUF], ymm15
    vmovupd [rsp + \BUF + 64], ymm14
    .endm

    .globl spark_faceflux
    .type  spark_faceflux, @function
    .p2align 4
spark_faceflux:
    push  rbx
    push  rbp
    push  r12
    push  r13
    push  r14
    push  r15
    sub   rsp, FRAME

    mov   rbx, rsi            /* q */
    mov   r12, rdx            /* shock */
    mov   r13, rcx            /* hybrid */
    mov   r15, rdi            /* n */
    mov   rbp, r8             /* flux */
    vmovsd [rsp+SVT], xmm0
    vmovsd [rsp+SVD], xmm1
    vmovsd [rsp+SVP], xmm2
    vmovsd [rsp+SVC], xmm3
    xor   r14d, r14d          /* f = 0 */

.Lloop:
    cmp   r14, r15
    jge   .Ldone
    /* rsi = &q[7*(f+4)] (cell f, first component) */
    mov   rsi, r14
    imul  rsi, rsi, 56
    add   rsi, rbx
    add   rsi, 224
    /* H = shock[f] | shock[f+1] */
    mov   r11, [r12+r14*8]
    or    r11, [r12+r14*8+8]

    /* -------- flattening: f~_{f-2} .. f~_{f+1} -------- */
    FLATT -80, FTD
    FLATT -24, FTD+8
    FLATT  32, FTD+16
    FLATT  88, FTD+24
    /* f_{f-1} = min(f~_{f-2}, f~_{f-1}, f~_f) ; f_f = min(f~_{f-1}, f~_f, f~_{f+1}) */
    vmovsd xmm0, [rsp+FTD]
    vminsd xmm0, xmm0, [rsp+FTD+8]
    vminsd xmm0, xmm0, [rsp+FTD+16]
    vmovsd [rsp+FLS], xmm0
    vmovsd xmm0, [rsp+FTD+8]
    vminsd xmm0, xmm0, [rsp+FTD+16]
    vminsd xmm0, xmm0, [rsp+FTD+24]
    vmovsd [rsp+FRS], xmm0

    /* -------- reconstruction (cell f-1 and cell f, 7 vars) -------- */
    WENO -168, BUFL, FLS       /* left  cell, vars 0-3 */
    WENO -136, BUFL+32, FLS    /* left  cell, vars 4-6 */
    WENO -112, BUFR, FRS       /* right cell, vars 0-3 */
    WENO  -80, BUFR+32, FRS    /* right cell, vars 4-6 */

    /* -------- face states: clamp rho, p -------- */
    vmovsd xmm0, [rsp+BUFL]            /* rho_L */
    vmaxsd xmm0, xmm0, [rsp+SVD]
    vmovsd xmm1, [rsp+BUFL+32]         /* p_L */
    vmaxsd xmm1, xmm1, [rsp+SVP]
    vmovsd xmm2, [rsp+BUFR+64]         /* rho_R */
    vmaxsd xmm2, xmm2, [rsp+SVD]
    vmovsd xmm3, [rsp+BUFR+96]         /* p_R */
    vmaxsd xmm3, xmm3, [rsp+SVP]
    vmovsd [rsp+RLs], xmm0
    vmovsd [rsp+PLs], xmm1
    vmovsd [rsp+RRs], xmm2
    vmovsd [rsp+PRs], xmm3

    /* -------- degenerate-state check (tiny) -------- */
    vmovsd xmm4, [rsp+SVT]
    vmovapd xmm5, xmm0
    vcomisd xmm5, xmm4
    jb .Lzero
    vmovapd xmm5, xmm1
    vcomisd xmm5, xmm4
    jb .Lzero
    vmovapd xmm5, xmm2
    vcomisd xmm5, xmm4
    jb .Lzero
    vmovapd xmm5, xmm3
    vcomisd xmm5, xmm4
    jb .Lzero

    /* -------- soundspeeds -------- */
    vmovsd xmm5, [rsp+BUFL+40]         /* g_L */
    vmulsd xmm5, xmm5, xmm1
    vdivsd xmm5, xmm5, xmm0
    vsqrtsd xmm5, xmm5, xmm5           /* c_L */
    vmovsd xmm6, [rsp+BUFR+104]        /* g_R */
    vmulsd xmm6, xmm6, xmm3
    vdivsd xmm6, xmm6, xmm2
    vsqrtsd xmm6, xmm6, xmm6           /* c_R */
    vmovsd xmm7, [rsp+BUFL+8]          /* u_L */
    vmovsd xmm8, [rsp+BUFR+72]         /* u_R */
    vsubsd xmm9, xmm7, xmm5
    vsubsd xmm10, xmm8, xmm6
    vminsd xmm9, xmm9, xmm10           /* S_L */
    vmovsd [rsp+SLs], xmm9
    vaddsd xmm10, xmm7, xmm5
    vaddsd xmm11, xmm8, xmm6
    vmaxsd xmm10, xmm10, xmm11         /* S_R */
    vmovsd [rsp+SRs], xmm10

    /* -------- E, F for L and R -------- */
    vmulsd xmm11, xmm7, xmm7           /* u_L^2 */
    vmovsd xmm12, [rsp+BUFL+16]        /* v_L */
    vmulsd xmm12, xmm12, xmm12
    vaddsd xmm11, xmm11, xmm12
    vmovsd xmm12, [rsp+BUFL+24]        /* w_L */
    vmulsd xmm12, xmm12, xmm12
    vaddsd xmm11, xmm11, xmm12
    vmulsd xmm11, xmm11, xmm0
    vmulsd xmm11, xmm11, [rip+S_HALF]
    vaddsd xmm11, xmm11, [rsp+BUFL+48] /* + eps_L */
    vmovsd [rsp+ELs], xmm11            /* E_L */
    vmulsd xmm12, xmm8, xmm8
    vmovsd xmm13, [rsp+BUFR+80]
    vmulsd xmm13, xmm13, xmm13
    vaddsd xmm12, xmm12, xmm13
    vmovsd xmm13, [rsp+BUFR+88]
    vmulsd xmm13, xmm13, xmm13
    vaddsd xmm12, xmm12, xmm13
    vmulsd xmm12, xmm12, xmm2
    vmulsd xmm12, xmm12, [rip+S_HALF]
    vaddsd xmm12, xmm12, [rsp+BUFR+112]
    vmovsd [rsp+ERs], xmm12            /* E_R */

    vmulsd xmm13, xmm0, xmm7           /* rho_L u_L */
    vmovsd [rsp+FRL], xmm13
    vmulsd xmm14, xmm13, xmm7
    vaddsd xmm14, xmm14, xmm1
    vmovsd [rsp+FRL+8], xmm14
    vmovsd xmm15, [rsp+BUFL+16]        /* v_L */
    vmulsd xmm14, xmm13, xmm15
    vmovsd [rsp+FRL+16], xmm14
    vmovsd xmm15, [rsp+BUFL+24]        /* w_L */
    vmulsd xmm14, xmm13, xmm15
    vmovsd [rsp+FRL+24], xmm14
    vaddsd xmm11, xmm11, xmm1
    vmulsd xmm11, xmm11, xmm7
    vmovsd [rsp+FRL+32], xmm14+0*0     /* placeholder replaced below */
    /* (recompute F4_L correctly) */
    vmovsd [rsp+FRL+32], xmm11

    vmulsd xmm13, xmm2, xmm8           /* rho_R u_R */
    vmovsd [rsp+FRR], xmm13
    vmulsd xmm14, xmm13, xmm8
    vaddsd xmm14, xmm14, xmm3
    vmovsd [rsp+FRR+8], xmm14
    vmovsd xmm15, [rsp+BUFR+80]        /* v_R */
    vmulsd xmm14, xmm13, xmm15
    vmovsd [rsp+FRR+16], xmm14
    vmovsd xmm15, [rsp+BUFR+88]        /* w_R */
    vmulsd xmm14, xmm13, xmm15
    vmovsd [rsp+FRR+24], xmm14
    vmovsd xmm12, [rsp+ERs]
    vaddsd xmm12, xmm12, xmm3
    vmulsd xmm12, xmm12, xmm8
    vmovsd [rsp+FRR+32], xmm12

    /* -------- q* = (rR uR NR - rL uL NL + pL - pR)/(rR NR - rL NL) --- */
    vmovsd xmm9, [rsp+SLs]
    vsubsd xmm9, xmm9, xmm7            /* N_L */
    vmovsd [rsp+NLs], xmm9
    vmovsd xmm10, [rsp+SRs]
    vsubsd xmm10, xmm10, xmm8          /* N_R */
    vmovsd [rsp+NRs], xmm10
    vmulsd xmm11, xmm2, xmm10
    vmulsd xmm12, xmm0, xmm9
    vsubsd xmm11, xmm11, xmm12         /* den */
    vmovsd xmm12, xmm2
    vmulsd xmm12, xmm12, xmm8
    vmulsd xmm12, xmm12, xmm10
    vmovsd xmm13, xmm0
    vmulsd xmm13, xmm13, xmm7
    vmulsd xmm13, xmm13, xmm9
    vsubsd xmm12, xmm12, xmm13
    vaddsd xmm12, xmm12, xmm1
    vsubsd xmm12, xmm12, xmm3
    vdivsd xmm12, xmm12, xmm11         /* q* */
    vmovsd [rsp+QSTs], xmm12

    /* -------- HLLC selection -------- */
    vmovsd xmm15, [rsp+SLs]
    vcomisd xmm15, [rip+LC_ZERO]
    jae .LBFL                          /* S_L >= 0 -> F_L */
    vcomisd xmm12, [rip+LC_ZERO]
    jae .LBLST                         /* S_L < 0, q* >= 0 -> L star */
    vmovsd xmm15, [rsp+SRs]
    vcomisd xmm15, [rip+LC_ZERO]
    jae .LBRST                         /* S_L < 0, q* < 0, S_R >= 0 -> R star */
    jmp .LBFRR                         /* otherwise -> F_R */

.LBFL:
    vmovsd xmm0, [rsp+FRL]
    vmovsd [rsp+FRB], xmm0
    vmovsd xmm0, [rsp+FRL+8]
    vmovsd [rsp+FRB+8], xmm0
    vmovsd xmm0, [rsp+FRL+16]
    vmovsd [rsp+FRB+16], xmm0
    vmovsd xmm0, [rsp+FRL+24]
    vmovsd [rsp+FRB+24], xmm0
    vmovsd xmm0, [rsp+FRL+32]
    vmovsd [rsp+FRB+32], xmm0
    jmp .Lhy

.LBFRR:
    vmovsd xmm0, [rsp+FRR]
    vmovsd [rsp+FRB], xmm0
    vmovsd xmm0, [rsp+FRR+8]
    vmovsd [rsp+FRB+8], xmm0
    vmovsd xmm0, [rsp+FRR+16]
    vmovsd [rsp+FRB+16], xmm0
    vmovsd xmm0, [rsp+FRR+24]
    vmovsd [rsp+FRB+24], xmm0
    vmovsd xmm0, [rsp+FRR+32]
    vmovsd [rsp+FRB+32], xmm0
    jmp .Lhy

/* --- S_L < 0, q* >= 0 : F = F_L + S_L (U*_L - U_L) --- */
.LBLST:
    vmovsd xmm0, [rsp+SLs]             /* S_L (multiplier) */
    vmovsd xmm1, [rsp+QSTs]            /* q* */
    vsubsd xmm2, xmm0, xmm1            /* D_L */
    vmovsd xmm3, [rsp+NLs]             /* N_L */
    vmovsd xmm4, [rsp+RLs]
    vmulsd xmm4, xmm4, xmm3
    vdivsd xmm4, xmm4, xmm2            /* rho N/D */
    vmulsd xmm5, xmm4, xmm1            /* (rho N/D) q* */
    vmovsd xmm6, [rsp+RLs]
    vmulsd xmm6, xmm6, [rsp+BUFL+16]   /* rho vL */
    vmulsd xmm6, xmm6, xmm3
    vdivsd xmm6, xmm6, xmm2            /* U2 */
    vmovsd xmm7, [rsp+RLs]
    vmulsd xmm7, xmm7, [rsp+BUFL+24]   /* rho wL */
    vmulsd xmm7, xmm7, xmm3
    vdivsd xmm7, xmm7, xmm2            /* U3 */
    vsubsd xmm8, xmm1, [rsp+BUFL+8]    /* q* - uL */
    vmovsd xmm9, [rsp+RLs]
    vmulsd xmm9, xmm9, xmm3
    vmulsd xmm9, xmm9, xmm8
    vaddsd xmm9, xmm9, [rsp+PLs]       /* p* */
    vmovsd xmm10, [rsp+ELs]
    vmulsd xmm10, xmm10, xmm3
    vmulsd xmm11, xmm9, xmm1
    vaddsd xmm10, xmm10, xmm11
    vmovsd xmm11, [rsp+PLs]
    vmulsd xmm11, xmm11, [rsp+BUFL+8]
    vsubsd xmm10, xmm10, xmm11
    vdivsd xmm10, xmm10, xmm2          /* U4 */
    vsubsd xmm12, xmm4, [rsp+RLs]
    vmulsd xmm12, xmm12, xmm0
    vaddsd xmm12, xmm12, [rsp+FRL]
    vmovsd [rsp+FRB], xmm12
    vmovsd xmm13, [rsp+RLs]
    vmulsd xmm13, xmm13, [rsp+BUFL+8]  /* rhoL uL */
    vsubsd xmm12, xmm5, xmm13
    vmulsd xmm12, xmm12, xmm0
    vaddsd xmm12, xmm12, [rsp+FRL+8]
    vmovsd [rsp+FRB+8], xmm12
    vmovsd xmm13, [rsp+RLs]
    vmulsd xmm13, xmm13, [rsp+BUFL+16]
    vsubsd xmm12, xmm6, xmm13
    vmulsd xmm12, xmm12, xmm0
    vaddsd xmm12, xmm12, [rsp+FRL+16]
    vmovsd [rsp+FRB+16], xmm12
    vmovsd xmm13, [rsp+RLs]
    vmulsd xmm13, xmm13, [rsp+BUFL+24]
    vsubsd xmm12, xmm7, xmm13
    vmulsd xmm12, xmm12, xmm0
    vaddsd xmm12, xmm12, [rsp+FRL+24]
    vmovsd [rsp+FRB+24], xmm12
    vsubsd xmm12, xmm10, [rsp+ELs]
    vmulsd xmm12, xmm12, xmm0
    vaddsd xmm12, xmm12, [rsp+FRL+32]
    vmovsd [rsp+FRB+32], xmm12
    jmp .Lhy

/* --- S_L < 0, q* < 0, S_R >= 0 : F = F_R + S_R (U*_R - U_R) --- */
.LBRST:
    vmovsd xmm0, [rsp+SRs]             /* S_R */
    vmovsd xmm1, [rsp+QSTs]            /* q* */
    vsubsd xmm2, xmm0, xmm1            /* D_R */
    vmovsd xmm3, [rsp+NRs]             /* N_R */
    vsubsd xmm8, xmm1, [rsp+BUFL+8]    /* q* - uL */
    vmovsd xmm9, [rsp+RLs]
    vmulsd xmm9, xmm9, [rsp+NLs]
    vmulsd xmm9, xmm9, xmm8
    vaddsd xmm9, xmm9, [rsp+PLs]       /* p*  (uses left state) */
    vmovsd xmm4, [rsp+RRs]
    vmulsd xmm4, xmm4, xmm3
    vdivsd xmm4, xmm4, xmm2            /* rho_R N_R/D_R */
    vmulsd xmm5, xmm4, xmm1            /* U1 */
    vmovsd xmm6, [rsp+RRs]
    vmulsd xmm6, xmm6, [rsp+BUFR+80]   /* * vR */
    vmulsd xmm6, xmm6, xmm3
    vdivsd xmm6, xmm6, xmm2            /* U2 */
    vmovsd xmm7, [rsp+RRs]
    vmulsd xmm7, xmm7, [rsp+BUFR+88]   /* * wR */
    vmulsd xmm7, xmm7, xmm3
    vdivsd xmm7, xmm7, xmm2            /* U3 */
    vmovsd xmm10, [rsp+ERs]
    vmulsd xmm10, xmm10, xmm3
    vmulsd xmm11, xmm9, xmm1
    vaddsd xmm10, xmm10, xmm11
    vmovsd xmm11, [rsp+PRs]
    vmulsd xmm11, xmm11, [rsp+BUFR+72] /* pR uR */
    vsubsd xmm10, xmm10, xmm11
    vdivsd xmm10, xmm10, xmm2          /* U4 */
    vsubsd xmm12, xmm4, [rsp+RRs]
    vmulsd xmm12, xmm12, xmm0
    vaddsd xmm12, xmm12, [rsp+FRR]
    vmovsd [rsp+FRB], xmm12
    vmovsd xmm13, [rsp+RRs]
    vmulsd xmm13, xmm13, [rsp+BUFR+72]
    vsubsd xmm12, xmm5, xmm13
    vmulsd xmm12, xmm12, xmm0
    vaddsd xmm12, xmm12, [rsp+FRR+8]
    vmovsd [rsp+FRB+8], xmm12
    vmovsd xmm13, [rsp+RRs]
    vmulsd xmm13, xmm13, [rsp+BUFR+80]
    vsubsd xmm12, xmm6, xmm13
    vmulsd xmm12, xmm12, xmm0
    vaddsd xmm12, xmm12, [rsp+FRR+16]
    vmovsd [rsp+FRB+16], xmm12
    vmovsd xmm13, [rsp+RRs]
    vmulsd xmm13, xmm13, [rsp+BUFR+88]
    vsubsd xmm12, xmm7, xmm13
    vmulsd xmm12, xmm12, xmm0
    vaddsd xmm12, xmm12, [rsp+FRR+24]
    vmovsd [rsp+FRB+24], xmm12
    vsubsd xmm12, xmm10, [rsp+ERs]
    vmulsd xmm12, xmm12, xmm0
    vaddsd xmm12, xmm12, [rsp+FRR+32]
    vmovsd [rsp+FRB+32], xmm12
    jmp .Lhy

/* -------- hybrid (HLL) override near shocks -------- */
.Lhy:
    test  r13, r13
    jz    .Lvisc
    test  r11, r11
    jz    .Lvisc
    vmovsd xmm15, [rsp+SLs]
    vcomisd xmm15, [rip+LC_ZERO]
    ja .LHFL                           /* S_L > 0 -> F_L */
    vmovsd xmm15, [rsp+SRs]
    vcomisd xmm15, [rip+LC_ZERO]
    jb .LHFRR                          /* S_L <= 0 and S_R < 0 -> F_R */
    /* F = (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) */
    vmovsd xmm14, [rsp+SRs]
    vmovsd xmm15, [rsp+SLs]
    vsubsd xmm12, xmm14, xmm15         /* denom */
    vmulsd xmm13, xmm14, xmm15         /* S_R S_L */
    vmovsd xmm0, [rsp+RRs]             /* v0: rhoR - rhoL */
    vsubsd xmm0, xmm0, [rsp+RLs]
    vmulsd xmm0, xmm0, xmm13
    vmulsd xmm1, xmm14, [rsp+FRL]
    vmulsd xmm2, xmm15, [rsp+FRR]
    vsubsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    vdivsd xmm0, xmm0, xmm12
    vmovsd [rsp+FRB], xmm0
    vmovsd xmm0, [rsp+RRs]             /* v1: rhoR uR - rhoL uL */
    vmulsd xmm0, xmm0, [rsp+BUFR+72]
    vmovsd xmm1, [rsp+RLs]
    vmulsd xmm1, xmm1, [rsp+BUFL+8]
    vsubsd xmm0, xmm0, xmm1
    vmulsd xmm0, xmm0, xmm13
    vmulsd xmm1, xmm14, [rsp+FRL+8]
    vmulsd xmm2, xmm15, [rsp+FRR+8]
    vsubsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    vdivsd xmm0, xmm0, xmm12
    vmovsd [rsp+FRB+8], xmm0
    vmovsd xmm0, [rsp+RRs]             /* v2: rhoR vR - rhoL vL */
    vmulsd xmm0, xmm0, [rsp+BUFR+80]
    vmovsd xmm1, [rsp+RLs]
    vmulsd xmm1, xmm1, [rsp+BUFL+16]
    vsubsd xmm0, xmm0, xmm1
    vmulsd xmm0, xmm0, xmm13
    vmulsd xmm1, xmm14, [rsp+FRL+16]
    vmulsd xmm2, xmm15, [rsp+FRR+16]
    vsubsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    vdivsd xmm0, xmm0, xmm12
    vmovsd [rsp+FRB+16], xmm0
    vmovsd xmm0, [rsp+RRs]             /* v3: rhoR wR - rhoL wL */
    vmulsd xmm0, xmm0, [rsp+BUFR+88]
    vmovsd xmm1, [rsp+RLs]
    vmulsd xmm1, xmm1, [rsp+BUFL+24]
    vsubsd xmm0, xmm0, xmm1
    vmulsd xmm0, xmm0, xmm13
    vmulsd xmm1, xmm14, [rsp+FRL+24]
    vmulsd xmm2, xmm15, [rsp+FRR+24]
    vsubsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    vdivsd xmm0, xmm0, xmm12
    vmovsd [rsp+FRB+24], xmm0
    vmovsd xmm0, [rsp+ERs]             /* v4: ER - EL */
    vsubsd xmm0, xmm0, [rsp+ELs]
    vmulsd xmm0, xmm0, xmm13
    vmulsd xmm1, xmm14, [rsp+FRL+32]
    vmulsd xmm2, xmm15, [rsp+FRR+32]
    vsubsd xmm1, xmm1, xmm2
    vaddsd xmm0, xmm0, xmm1
    vdivsd xmm0, xmm0, xmm12
    vmovsd [rsp+FRB+32], xmm0
    jmp .Lvisc

.LHFL:
    vmovsd xmm0, [rsp+FRL]
    vmovsd [rsp+FRB], xmm0
    vmovsd xmm0, [rsp+FRL+8]
    vmovsd [rsp+FRB+8], xmm0
    vmovsd xmm0, [rsp+FRL+16]
    vmovsd [rsp+FRB+16], xmm0
    vmovsd xmm0, [rsp+FRL+24]
    vmovsd [rsp+FRB+24], xmm0
    vmovsd xmm0, [rsp+FRL+32]
    vmovsd [rsp+FRB+32], xmm0
    jmp .Lvisc

.LHFRR:
    vmovsd xmm0, [rsp+FRR]
    vmovsd [rsp+FRB], xmm0
    vmovsd xmm0, [rsp+FRR+8]
    vmovsd [rsp+FRB+8], xmm0
    vmovsd xmm0, [rsp+FRR+16]
    vmovsd [rsp+FRB+16], xmm0
    vmovsd xmm0, [rsp+FRR+24]
    vmovsd [rsp+FRB+24], xmm0
    vmovsd xmm0, [rsp+FRR+32]
    vmovsd [rsp+FRB+32], xmm0
    jmp .Lvisc

/* -------- zero Riemann flux (degenerate density/pressure) -------- */
.Lzero:
    vxorpd xmm0, xmm0, xmm0
    vmovups [rsp+FRB], xmm0
    vmovups [rsp+FRB+16], xmm0
    vmovsd [rsp+FRB+32], xmm0

/* -------- artificial viscosity from unaveraged cells f-1 and f ----- */
.Lvisc:
    vmovsd xmm1, [rsi-48]              /* u_A */
    vsubsd xmm1, xmm1, [rsi+8]         /* u_A - u_B */
    vmaxsd xmm1, xmm1, [rip+LC_ZERO]
    vmulsd xmm1, xmm1, [rsp+SVC]       /* nu */
    vsubsd xmm2, [rsi-56], [rsi]       /* rho_A - rho_B */
    vmulsd xmm3, xmm1, xmm2
    vaddsd xmm3, xmm3, [rsp+FRB]
    vmovsd [rsp+FRB], xmm3
    vmovsd xmm2, [rsi-56]              /* rho_A u_A - rho_B u_B */
    vmulsd xmm2, xmm2, [rsi-48]
    vmovsd xmm3, [rsi]
    vmulsd xmm3, xmm3, [rsi+8]
    vsubsd xmm2, xmm2, xmm3
    vmulsd xmm3, xmm1, xmm2
    vaddsd xmm3, xmm3, [rsp+FRB+8]
    vmovsd [rsp+FRB+8], xmm3
    vmovsd xmm2, [rsi-56]              /* rho_A v_A - rho_B v_B */
    vmulsd xmm2, xmm2, [rsi-40]
    vmovsd xmm3, [rsi]
    vmulsd xmm3, xmm3, [rsi+16]
    vsubsd xmm2, xmm2, xmm3
    vmulsd xmm3, xmm1, xmm2
    vaddsd xmm3, xmm3, [rsp+FRB+16]
    vmovsd [rsp+FRB+16], xmm3
    vmovsd xmm2, [rsi-56]              /* rho_A w_A - rho_B w_B */
    vmulsd xmm2, xmm2, [rsi-32]
    vmovsd xmm3, [rsi]
    vmulsd xmm3, xmm3, [rsi+24]
    vsubsd xmm2, xmm2, xmm3
    vmulsd xmm3, xmm1, xmm2
    vaddsd xmm3, xmm3, [rsp+FRB+24]
    vmovsd [rsp+FRB+24], xmm3
    /* E^v_A */
    vmovsd xmm2, [rsi-48]
    vmulsd xmm2, xmm2, xmm2
    vmovsd xmm3, [rsi-40]
    vmulsd xmm3, xmm3, xmm3
    vaddsd xmm2, xmm2, xmm3
    vmovsd xmm3, [rsi-32]
    vmulsd xmm3, xmm3, xmm3
    vaddsd xmm2, xmm2, xmm3
    vmulsd xmm2, xmm2, [rsi-56]
    vmulsd xmm2, xmm2, [rip+S_HALF]
    vaddsd xmm2, xmm2, [rsi-8]
    /* E^v_B */
    vmovsd xmm3, [rsi+8]
    vmulsd xmm3, xmm3, xmm3
    vmovsd xmm4, [rsi+16]
    vmulsd xmm4, xmm4, xmm4
    vaddsd xmm3, xmm3, xmm4
    vmovsd xmm4, [rsi+24]
    vmulsd xmm4, xmm4, xmm4
    vaddsd xmm3, xmm3, xmm4
    vmulsd xmm3, xmm3, [rsi]
    vmulsd xmm3, xmm3, [rip+S_HALF]
    vaddsd xmm3, xmm3, [rsi+48]
    vsubsd xmm4, xmm2, xmm3            /* E^v_A - E^v_B */
    vmulsd xmm4, xmm4, xmm1
    vaddsd xmm4, xmm4, [rsp+FRB+32]
    vmovsd [rsp+FRB+32], xmm4

    /* -------- store flux at face f -------- */
    mov   rax, r14
    imul  rax, rax, 40
    lea   r10, [rbp+rax]
    vmovsd xmm0, [rsp+FRB]
    vmovsd [r10], xmm0
    vmovsd xmm0, [rsp+FRB+8]
    vmovsd [r10+8], xmm0
    vmovsd xmm0, [rsp+FRB+16]
    vmovsd [r10+16], xmm0
    vmovsd xmm0, [rsp+FRB+24]
    vmovsd [r10+24], xmm0
    vmovsd xmm0, [rsp+FRB+32]
    vmovsd [r10+32], xmm0

    inc   r14
    jmp   .Lloop

.Ldone:
    add   rsp, FRAME
    pop   r15
    pop   r14
    pop   r13
    pop   r12
    pop   rbp
    pop   rbx
    ret

    .section .note.GNU-stack,"",@progbits
