/* spark_faceflux.S -- WENO5/PPM face fluxes with flattening, HLL/HLLC
 * Riemann solvers and artificial viscosity.
 * GNU assembler, AT&T syntax, x86-64 System V. AVX only (no AVX-512). */

    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function

/* stack frame offsets (rsp-relative) */
    .set TINY,   0
    .set SDENS,  8
    .set SPRES,  16
    .set CVISC,  24
    .set UL,     32       /* U_L: 5 doubles        */
    .set FL,     72       /* F_L                   */
    .set UR,     112      /* U_R                   */
    .set FR,     152      /* F_R                   */
    .set FU,     192      /* final flux F          */
    .set SLV,    232
    .set SRV,    240
    .set QSV,    248
    .set PSV,    256
    .set CLV,    264
    .set CRV,    272
    .set TBV,    280      /* rho_R*(SR-u_R)        */
    .set TDV,    288      /* rho_L*(SL-u_L)        */
    .set PVRL,   296      /* right[] of cell c-1 (L state), 7 doubles */
    .set CULF,   352      /* left[]  of cell c   (R state), 7 doubles */
    .set CURR,   408      /* right[] of cell c, 7 doubles             */
    .set MFLAT,  464
    .set ELV,    472
    .set ERV,    480
    .set D85,    488
    .set DF2,    496
    .set K13,    504

spark_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $512, %rsp

    mov  %rdi, %rbp             /* n      */
    mov  %rsi, %r12             /* q      */
    mov  %rdx, %r13             /* shock  */
    mov  %rcx, %r15             /* hybrid */
    mov  %r8,  %r14             /* flux   */
    vmovsd %xmm0, TINY(%rsp)
    vmovsd %xmm1, SDENS(%rsp)
    vmovsd %xmm2, SPRES(%rsp)
    vmovsd %xmm3, CVISC(%rsp)

    vmovsd kc_e85(%rip), %xmm0
    vsubsd kc_e75(%rip), %xmm0, %xmm0
    vmovsd %xmm0, D85(%rsp)                 /* 0.85-0.75 */
    vmovsd kc_e75(%rip), %xmm0
    vsubsd kc_025(%rip), %xmm0, %xmm0
    vmovsd %xmm0, DF2(%rsp)                 /* 0.75-0.25 */
    vmovsd kc_13(%rip), %xmm0
    vdivsd kc_12(%rip), %xmm0, %xmm0
    vmovsd %xmm0, K13(%rsp)                 /* 13/12 */

    lea  168(%r12), %rsi        /* base of cell c = -1 */
    mov  $-1, %rbx

/* ========================= cell loop ========================= */
.Lcell:
/* ---------- 1. flattening coefficient (xmm7 = m) ---------- */
    lea  -56(%rsi), %rdi        /* base of cell j, starting j = c-1 */
    vmovsd kc_one(%rip), %xmm7
    mov  $3, %eax
.Lflat:
    vmovsd 88(%rdi), %xmm0                   /* p[j+1] */
    vsubsd -24(%rdi), %xmm0, %xmm0           /* - p[j-1] */
    vandpd kc_abs(%rip), %xmm0, %xmm0        /* d1 */
    vmovsd 144(%rdi), %xmm1                  /* p[j+2] */
    vsubsd -80(%rdi), %xmm1, %xmm1           /* - p[j-2] */
    vandpd kc_abs(%rip), %xmm1, %xmm1        /* d2 */
    vmaxsd kc_e99(%rip), %xmm1, %xmm1
    vdivsd %xmm1, %xmm0, %xmm0               /* beta */
    vmovsd 40(%rdi), %xmm2                   /* gamma[j] */
    vmulsd 32(%rdi), %xmm2, %xmm2            /* gamma[j]*p[j] */
    vmovsd 88(%rdi), %xmm3
    vsubsd -24(%rdi), %xmm3, %xmm3
    vandpd kc_abs(%rip), %xmm3, %xmm3        /* d1 */
    vdivsd %xmm2, %xmm3, %xmm3               /* z */
    vmovsd kc_e85(%rip), %xmm4
    vsubsd %xmm0, %xmm4, %xmm4               /* 0.85 - beta */
    vdivsd D85(%rsp), %xmm4, %xmm4
    vminsd kc_one(%rip), %xmm4, %xmm4
    vmaxsd kc_zero(%rip), %xmm4, %xmm4       /* g */
    vmovsd 64(%rdi), %xmm5                   /* u[j+1] */
    vcomisd -48(%rdi), %xmm5                 /* vs u[j-1] */
    jae  .Lfltg1
    vmovsd kc_e75(%rip), %xmm5
    vsubsd %xmm3, %xmm5, %xmm5               /* 0.75 - z */
    vdivsd DF2(%rsp), %xmm5, %xmm5
    vminsd kc_one(%rip), %xmm5, %xmm5
    vmaxsd kc_zero(%rip), %xmm5, %xmm5
    vmaxsd %xmm5, %xmm4, %xmm4               /* g = max(g, gvel) */
    jmp  .Lflte
.Lfltg1:
    vmovsd kc_one(%rip), %xmm4
.Lflte:
    vminsd %xmm4, %xmm7, %xmm7               /* m = min(m, g) */
    add  $56, %rdi
    dec  %eax
    jnz  .Lflat
    vmovsd %xmm7, MFLAT(%rsp)

/* ---------- 2. WENO face states, k = 0..6 ---------- */
    xor  %edx, %edx              /* rdx = 8*k */
.Lwenk:
    vmovsd -112(%rsi,%rdx), %xmm0        /* s0 */
    vmovsd -56(%rsi,%rdx), %xmm1         /* s1 */
    vmovsd (%rsi,%rdx), %xmm2            /* s2 */
    vmovsd 56(%rsi,%rdx), %xmm3          /* s3 */
    vmovsd 112(%rsi,%rdx), %xmm4         /* s4 */

/* b1 -> xmm5 */
    vaddsd %xmm1, %xmm1, %xmm8
    vsubsd %xmm8, %xmm0, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9             /* s0-2s1+s2 */
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd K13(%rsp), %xmm9, %xmm9
    vaddsd %xmm8, %xmm8, %xmm8             /* 4s1 */
    vaddsd %xmm2, %xmm2, %xmm5
    vaddsd %xmm2, %xmm5, %xmm5             /* 3s2 */
    vsubsd %xmm8, %xmm5, %xmm5
    vaddsd %xmm0, %xmm5, %xmm5             /* s0-4s1+3s2 */
    vmulsd %xmm5, %xmm5, %xmm5
    vmulsd kc_qtr(%rip), %xmm5, %xmm5
    vaddsd %xmm9, %xmm5, %xmm5             /* b1 */

/* b2 -> xmm6 */
    vaddsd %xmm2, %xmm2, %xmm8             /* 2s2 */
    vsubsd %xmm8, %xmm1, %xmm8
    vaddsd %xmm3, %xmm8, %xmm8             /* s1-2s2+s3 */
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd K13(%rsp), %xmm8, %xmm8
    vsubsd %xmm3, %xmm1, %xmm9             /* s1-s3 */
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd kc_qtr(%rip), %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm6             /* b2 */

/* b3 -> xmm7 */
    vaddsd %xmm3, %xmm3, %xmm8             /* 2s3 */
    vsubsd %xmm8, %xmm2, %xmm8
    vaddsd %xmm4, %xmm8, %xmm8             /* s2-2s3+s4 */
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd K13(%rsp), %xmm8, %xmm8
    vaddsd %xmm2, %xmm2, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9             /* 3s2 */
    vaddsd %xmm3, %xmm3, %xmm10
    vaddsd %xmm3, %xmm10, %xmm10           /* 4s3 */
    vsubsd %xmm10, %xmm9, %xmm9
    vaddsd %xmm4, %xmm9, %xmm9             /* 3s2-4s3+s4 */
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd kc_qtr(%rip), %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm7             /* b3 */

/* tau -> xmm8 ; c1,c2,c3 -> xmm9,10,11 */
    vsubsd %xmm7, %xmm5, %xmm8
    vandpd kc_abs(%rip), %xmm8, %xmm8      /* tau */
    vaddsd kc_e36(%rip), %xmm5, %xmm9
    vdivsd %xmm9, %xmm8, %xmm9
    vaddsd kc_one(%rip), %xmm9, %xmm9      /* c1 */
    vaddsd kc_e36(%rip), %xmm6, %xmm10
    vdivsd %xmm10, %xmm8, %xmm10
    vaddsd kc_one(%rip), %xmm10, %xmm10    /* c2 */
    vaddsd kc_e36(%rip), %xmm7, %xmm11
    vdivsd %xmm11, %xmm8, %xmm11
    vaddsd kc_one(%rip), %xmm11, %xmm11    /* c3 */

/* right weights (0.1,0.6,0.3) -> 12,13,14 ; left weights (0.3,0.6,0.1) -> 5,6,7 */
    vmulsd kc_tent(%rip), %xmm9, %xmm12
    vmulsd kc_sxty(%rip), %xmm10, %xmm13
    vmulsd kc_thty(%rip), %xmm11, %xmm14
    vaddsd %xmm13, %xmm12, %xmm15
    vaddsd %xmm14, %xmm15, %xmm15
    vdivsd %xmm15, %xmm12, %xmm12          /* w1r */
    vdivsd %xmm15, %xmm13, %xmm13          /* w2r */
    vdivsd %xmm15, %xmm14, %xmm14          /* w3r */
    vmulsd kc_thty(%rip), %xmm9, %xmm5
    vmulsd kc_sxty(%rip), %xmm10, %xmm6
    vmulsd kc_tent(%rip), %xmm11, %xmm7
    vaddsd %xmm6, %xmm5, %xmm15
    vaddsd %xmm7, %xmm15, %xmm15
    vdivsd %xmm15, %xmm5, %xmm5            /* w1l */
    vdivsd %xmm15, %xmm6, %xmm6            /* w2l */
    vdivsd %xmm15, %xmm7, %xmm7            /* w3l */

/* right polynomials -> 8,9,10 ; r -> xmm12 */
    vaddsd %xmm0, %xmm0, %xmm8             /* 2s0 */
    vmulsd kc_sevn(%rip), %xmm1, %xmm15
    vsubsd %xmm15, %xmm8, %xmm8
    vmulsd kc_elev(%rip), %xmm2, %xmm15
    vaddsd %xmm15, %xmm8, %xmm8
    vdivsd kc_six(%rip), %xmm8, %xmm8      /* P1 */
    vmulsd kc_five(%rip), %xmm2, %xmm9
    vsubsd %xmm1, %xmm9, %xmm9
    vaddsd %xmm3, %xmm9, %xmm9
    vaddsd %xmm3, %xmm9, %xmm9
    vdivsd kc_six(%rip), %xmm9, %xmm9      /* P2 */
    vaddsd %xmm2, %xmm2, %xmm10
    vmulsd kc_five(%rip), %xmm3, %xmm15
    vaddsd %xmm15, %xmm10, %xmm10
    vsubsd %xmm4, %xmm10, %xmm10
    vdivsd kc_six(%rip), %xmm10, %xmm10    /* P3 */
    vmulsd %xmm8, %xmm12, %xmm12
    vmulsd %xmm9, %xmm13, %xmm13
    vmulsd %xmm10, %xmm14, %xmm14
    vaddsd %xmm13, %xmm12, %xmm12
    vaddsd %xmm14, %xmm12, %xmm12          /* r */

/* left polynomials ; l -> xmm5 */
    vmulsd kc_five(%rip), %xmm1, %xmm8     /* 5s1 */
    vsubsd %xmm0, %xmm8, %xmm8
    vaddsd %xmm2, %xmm8, %xmm8
    vaddsd %xmm2, %xmm8, %xmm8
    vdivsd kc_six(%rip), %xmm8, %xmm8      /* Q1 */
    vaddsd %xmm1, %xmm1, %xmm9             /* 2s1 */
    vmulsd kc_five(%rip), %xmm2, %xmm10
    vaddsd %xmm9, %xmm10, %xmm10
    vsubsd %xmm3, %xmm10, %xmm10
    vdivsd kc_six(%rip), %xmm10, %xmm10    /* Q2 */
    vmulsd kc_elev(%rip), %xmm2, %xmm9     /* 11s2 */
    vmulsd kc_sevn(%rip), %xmm3, %xmm11
    vsubsd %xmm11, %xmm9, %xmm9
    vaddsd %xmm4, %xmm9, %xmm9
    vaddsd %xmm4, %xmm9, %xmm9
    vdivsd kc_six(%rip), %xmm9, %xmm9      /* Q3 */
    vmulsd %xmm8, %xmm5, %xmm5
    vmulsd %xmm10, %xmm6, %xmm6
    vmulsd %xmm9, %xmm7, %xmm7
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5             /* l */

/* flattening blend: x = f*x + (1-f)*s2 */
    vmovsd MFLAT(%rsp), %xmm11
    vmulsd %xmm12, %xmm11, %xmm13          /* f*r */
    vmovsd kc_one(%rip), %xmm14
    vsubsd %xmm11, %xmm14, %xmm14
    vmulsd %xmm2, %xmm14, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13          /* r */
    vmulsd %xmm5, %xmm11, %xmm15           /* f*l */
    vmovsd kc_one(%rip), %xmm14
    vsubsd %xmm11, %xmm14, %xmm14
    vmulsd %xmm2, %xmm14, %xmm14
    vaddsd %xmm14, %xmm15, %xmm15          /* l */

/* monotonicity clip: if (r-s2)*(s2-l) <= 0 then r = l = s2 */
    vsubsd %xmm2, %xmm13, %xmm12           /* r - s2 */
    vsubsd %xmm15, %xmm2, %xmm14           /* s2 - l */
    vmulsd %xmm14, %xmm12, %xmm12
    vcomisd kc_zero(%rip), %xmm12
    ja   .Lstorek
    vmovapd %xmm2, %xmm13
    vmovapd %xmm2, %xmm15
.Lstorek:
    vmovsd %xmm13, CURR(%rsp,%rdx)
    vmovsd %xmm15, CULF(%rsp,%rdx)
    add  $8, %rdx
    cmp  $56, %rdx
    jl   .Lwenk

/* floors on rho (k=0) and p (k=4) in left[] and right[] */
    vmovsd CURR(%rsp), %xmm0
    vmaxsd SDENS(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, CURR(%rsp)
    vmovsd CULF(%rsp), %xmm0
    vmaxsd SDENS(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, CULF(%rsp)
    vmovsd CURR+32(%rsp), %xmm0
    vmaxsd SPRES(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, CURR+32(%rsp)
    vmovsd CULF+32(%rsp), %xmm0
    vmaxsd SPRES(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, CULF+32(%rsp)

/* no face for c < 0 */
    test %rbx, %rbx
    js   .Lnextc

/* ============ 3. Riemann flux, face f = c, L=PVRL, R=CULF ============ */
    vmovsd PVRL(%rsp), %xmm0               /* rho_L */
    vcomisd kc_zero(%rip), %xmm0
    jbe  .Lzc2
    vcomisd TINY(%rsp), %xmm0
    jb   .Lzflux
.Lzc2:
    vmovsd CULF(%rsp), %xmm0               /* rho_R */
    vcomisd kc_zero(%rip), %xmm0
    jbe  .Lzc3
    vcomisd TINY(%rsp), %xmm0
    jb   .Lzflux
.Lzc3:
    vmovsd PVRL+32(%rsp), %xmm0            /* p_L */
    vcomisd kc_zero(%rip), %xmm0
    jbe  .Lzc4
    vcomisd TINY(%rsp), %xmm0
    jb   .Lzflux
.Lzc4:
    vmovsd CULF+32(%rsp), %xmm0            /* p_R */
    vcomisd kc_zero(%rip), %xmm0
    jbe  .Lzok
    vcomisd TINY(%rsp), %xmm0
    jb   .Lzflux
.Lzok:
/* sound speeds */
    vmovsd PVRL+40(%rsp), %xmm0            /* gamma_L */
    vmulsd PVRL+32(%rsp), %xmm0, %xmm0     /* *p_L */
    vdivsd PVRL(%rsp), %xmm0, %xmm0        /* /rho_L */
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, CLV(%rsp)
    vmovsd CULF+40(%rsp), %xmm0            /* gamma_R */
    vmulsd CULF+32(%rsp), %xmm0, %xmm0
    vdivsd CULF(%rsp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, CRV(%rsp)
/* SL, SR */
    vmovsd PVRL+8(%rsp), %xmm1             /* uL */
    vmovsd CULF+8(%rsp), %xmm2             /* uR */
    vsubsd CLV(%rsp), %xmm1, %xmm3         /* uL - cL */
    vsubsd CRV(%rsp), %xmm2, %xmm4         /* uR - cR */
    vminsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, SLV(%rsp)
    vaddsd CLV(%rsp), %xmm1, %xmm3
    vaddsd CRV(%rsp), %xmm2, %xmm4
    vmaxsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, SRV(%rsp)
/* E_L, E_R */
    vmovsd PVRL+8(%rsp), %xmm1
    vmulsd %xmm1, %xmm1, %xmm5
    vmovsd PVRL+16(%rsp), %xmm2
    vmulsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd PVRL+24(%rsp), %xmm2
    vmulsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd kc_half(%rip), %xmm5, %xmm6
    vmulsd PVRL(%rsp), %xmm6, %xmm6        /* *rho_L */
    vaddsd PVRL+48(%rsp), %xmm6, %xmm6     /* + re_L */
    vmovsd %xmm6, ELV(%rsp)
    vmovsd %xmm6, UL+32(%rsp)
    vmovsd CULF+8(%rsp), %xmm1
    vmulsd %xmm1, %xmm1, %xmm5
    vmovsd CULF+16(%rsp), %xmm2
    vmulsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd CULF+24(%rsp), %xmm2
    vmulsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd kc_half(%rip), %xmm5, %xmm6
    vmulsd CULF(%rsp), %xmm6, %xmm6
    vaddsd CULF+48(%rsp), %xmm6, %xmm6
    vmovsd %xmm6, ERV(%rsp)
    vmovsd %xmm6, UR+32(%rsp)
/* U_L, F_L */
    vmovsd PVRL(%rsp), %xmm7               /* rho_L */
    vmovsd %xmm7, UL(%rsp)
    vmulsd PVRL+8(%rsp), %xmm7, %xmm8
    vmovsd %xmm8, UL+8(%rsp)
    vmulsd PVRL+16(%rsp), %xmm7, %xmm8
    vmovsd %xmm8, UL+16(%rsp)
    vmulsd PVRL+24(%rsp), %xmm7, %xmm8
    vmovsd %xmm8, UL+24(%rsp)

    vmovsd PVRL+8(%rsp), %xmm9             /* uL */
    vmulsd %xmm9, %xmm7, %xmm8             /* rhoL*uL */
    vmovsd %xmm8, FL(%rsp)
    vmulsd %xmm9, %xmm8, %xmm10
    vaddsd PVRL+32(%rsp), %xmm10, %xmm10   /* +pL */
    vmovsd %xmm10, FL+8(%rsp)
    vmovsd PVRL+16(%rsp), %xmm10
    vmulsd %xmm8, %xmm10, %xmm10
    vmovsd %xmm10, FL+16(%rsp)
    vmovsd PVRL+24(%rsp), %xmm10
    vmulsd %xmm8, %xmm10, %xmm10
    vmovsd %xmm10, FL+24(%rsp)
    vmovsd ELV(%rsp), %xmm10
    vaddsd PVRL+32(%rsp), %xmm10, %xmm10
    vmulsd %xmm9, %xmm10, %xmm10
    vmovsd %xmm10, FL+32(%rsp)
/* U_R, F_R */
    vmovsd CULF(%rsp), %xmm7               /* rho_R */
    vmovsd %xmm7, UR(%rsp)
    vmulsd CULF+8(%rsp), %xmm7, %xmm8
    vmovsd %xmm8, UR+8(%rsp)
    vmulsd CULF+16(%rsp), %xmm7, %xmm8
    vmovsd %xmm8, UR+16(%rsp)
    vmulsd CULF+24(%rsp), %xmm7, %xmm8
    vmovsd %xmm8, UR+24(%rsp)

    vmovsd CULF+8(%rsp), %xmm9             /* uR */
    vmulsd %xmm9, %xmm7, %xmm8
    vmovsd %xmm8, FR(%rsp)
    vmulsd %xmm9, %xmm8, %xmm10
    vaddsd CULF+32(%rsp), %xmm10, %xmm10
    vmovsd %xmm10, FR+8(%rsp)
    vmovsd CULF+16(%rsp), %xmm10
    vmulsd %xmm8, %xmm10, %xmm10
    vmovsd %xmm10, FR+16(%rsp)
    vmovsd CULF+24(%rsp), %xmm10
    vmulsd %xmm8, %xmm10, %xmm10
    vmovsd %xmm10, FR+24(%rsp)
    vmovsd ERV(%rsp), %xmm10
    vaddsd CULF+32(%rsp), %xmm10, %xmm10
    vmulsd %xmm9, %xmm10, %xmm10
    vmovsd %xmm10, FR+32(%rsp)

    test %r15, %r15
    jz   .Lupw
    cmpq $0, (%r13,%rbx,8)                 /* shock of cell f-1 */
    jne  .Lhll
    cmpq $0, 8(%r13,%rbx,8)                /* shock of cell f */
    jne  .Lhll
.Lupw:
    vmovsd SLV(%rsp), %xmm0
    vcomisd kc_zero(%rip), %xmm0
    jae  .LuseFL                           /* SL >= 0 -> F_L */

/* ---- HLLC ---- */
    vmovsd SRV(%rsp), %xmm0
    vsubsd CULF+8(%rsp), %xmm0, %xmm0      /* SR - uR */
    vmovsd CULF(%rsp), %xmm1               /* rhoR */
    vmulsd CULF+8(%rsp), %xmm1, %xmm2      /* rhoR*uR */
    vmulsd %xmm0, %xmm2, %xmm2             /* rhoR*uR*(SR-uR) */
    vmulsd %xmm1, %xmm0, %xmm0             /* rhoR*(SR-uR) */
    vmovsd %xmm0, TBV(%rsp)
    vmovsd SLV(%rsp), %xmm0
    vsubsd PVRL+8(%rsp), %xmm0, %xmm0      /* SL - uL */
    vmovsd PVRL(%rsp), %xmm1               /* rhoL */
    vmulsd PVRL+8(%rsp), %xmm1, %xmm3      /* rhoL*uL */
    vmulsd %xmm0, %xmm3, %xmm3             /* rhoL*uL*(SL-uL) */
    vmulsd %xmm1, %xmm0, %xmm0             /* rhoL*(SL-uL) */
    vmovsd %xmm0, TDV(%rsp)
    vsubsd %xmm3, %xmm2, %xmm2             /* numerator */
    vaddsd PVRL+32(%rsp), %xmm2, %xmm2     /* + p_L */
    vsubsd CULF+32(%rsp), %xmm2, %xmm2     /* - p_R */
    vmovsd TBV(%rsp), %xmm3
    vsubsd TDV(%rsp), %xmm3, %xmm3         /* denominator = TBV - TDV */
    vdivsd %xmm3, %xmm2, %xmm2             /* qs */
    vmovsd %xmm2, QSV(%rsp)
    vsubsd PVRL+8(%rsp), %xmm2, %xmm0      /* qs - uL */
    vmulsd TDV(%rsp), %xmm0, %xmm0
    vaddsd PVRL+32(%rsp), %xmm0, %xmm0     /* ps */
    vmovsd %xmm0, PSV(%rsp)

    vcomisd kc_zero(%rip), %xmm2           /* qs */
    jae  .LstarL                           /* qs >= 0 -> K=L, S=SL */
    vmovsd SRV(%rsp), %xmm0
    vcomisd kc_zero(%rip), %xmm0
    jae  .LstarR                           /* SR >= 0 -> K=R, S=SR */
    jmp  .LuseFR                           /* else F <- F_R */

.LstarL:
    vmovsd SLV(%rsp), %xmm0                /* S */
    vmovsd PVRL(%rsp), %xmm1               /* rhoK */
    vmovsd PVRL+8(%rsp), %xmm2             /* uK */
    vmovsd PVRL+16(%rsp), %xmm3            /* vK */
    vmovsd PVRL+24(%rsp), %xmm4            /* wK */
    vmovsd PVRL+32(%rsp), %xmm5            /* pK */
    vmovsd ELV(%rsp), %xmm6                /* E_K */
    lea  UL(%rsp), %r11                    /* U_K */
    lea  FL(%rsp), %rax                    /* F_K */
    jmp  .Lstcalc
.LstarR:
    vmovsd SRV(%rsp), %xmm0                /* S */
    vmovsd CULF(%rsp), %xmm1
    vmovsd CULF+8(%rsp), %xmm2
    vmovsd CULF+16(%rsp), %xmm3
    vmovsd CULF+24(%rsp), %xmm4
    vmovsd CULF+32(%rsp), %xmm5
    vmovsd ERV(%rsp), %xmm6
    lea  UR(%rsp), %r11
    lea  FR(%rsp), %rax
    /* fall through */
.Lstcalc:
    vsubsd QSV(%rsp), %xmm0, %xmm7         /* d = S - qs */
    vsubsd %xmm2, %xmm0, %xmm8             /* S - uK */
    vmulsd %xmm1, %xmm8, %xmm8             /* rhoK*(S-uK) */
    vdivsd %xmm7, %xmm8, %xmm8             /* Us0 */
    vsubsd %xmm2, %xmm0, %xmm9
    vmulsd %xmm6, %xmm9, %xmm9             /* E_K*(S-uK) */
    vdivsd %xmm7, %xmm9, %xmm9
    vmovsd PSV(%rsp), %xmm10
    vmulsd QSV(%rsp), %xmm10, %xmm10       /* ps*qs */
    vmulsd %xmm2, %xmm5, %xmm11            /* uK*pK */
    vsubsd %xmm11, %xmm10, %xmm10
    vdivsd %xmm7, %xmm10, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9            /* Us4 */
    vsubsd (%r11), %xmm8, %xmm12           /* Us0 - U_K0 */
    vmulsd %xmm0, %xmm12, %xmm12
    vaddsd (%rax), %xmm12, %xmm12
    vmovsd %xmm12, FU(%rsp)
    vmulsd QSV(%rsp), %xmm8, %xmm12        /* Us1 = Us0*qs */
    vsubsd 8(%r11), %xmm12, %xmm12
    vmulsd %xmm0, %xmm12, %xmm12
    vaddsd 8(%rax), %xmm12, %xmm12
    vmovsd %xmm12, FU+8(%rsp)
    vmulsd %xmm3, %xmm8, %xmm12            /* Us2 = Us0*vK */
    vsubsd 16(%r11), %xmm12, %xmm12
    vmulsd %xmm0, %xmm12, %xmm12
    vaddsd 16(%rax), %xmm12, %xmm12
    vmovsd %xmm12, FU+16(%rsp)
    vmulsd %xmm4, %xmm8, %xmm12            /* Us3 = Us0*wK */
    vsubsd 24(%r11), %xmm12, %xmm12
    vmulsd %xmm0, %xmm12, %xmm12
    vaddsd 24(%rax), %xmm12, %xmm12
    vmovsd %xmm12, FU+24(%rsp)
    vsubsd 32(%r11), %xmm9, %xmm12         /* Us4 - U_K4 */
    vmulsd %xmm0, %xmm12, %xmm12
    vaddsd 32(%rax), %xmm12, %xmm12
    vmovsd %xmm12, FU+32(%rsp)
    jmp  .Lvisc

.LuseFL:
    vmovups FL(%rsp), %ymm0
    vmovups %ymm0, FU(%rsp)
    vmovsd FL+32(%rsp), %xmm0
    vmovsd %xmm0, FU+32(%rsp)
    jmp  .Lvisc
.LuseFR:
    vmovups FR(%rsp), %ymm0
    vmovups %ymm0, FU(%rsp)
    vmovsd FR+32(%rsp), %xmm0
    vmovsd %xmm0, FU+32(%rsp)
    jmp  .Lvisc

.Lhll:
    vmovsd SLV(%rsp), %xmm0
    vcomisd kc_zero(%rip), %xmm0
    ja   .LuseFL                           /* SL > 0 -> F_L */
    vmovsd SRV(%rsp), %xmm0
    vcomisd kc_zero(%rip), %xmm0
    jb   .LuseFR                           /* SR < 0 -> F_R */
    vmovsd SLV(%rsp), %xmm0
    vmovsd SRV(%rsp), %xmm1
    vmulsd %xmm0, %xmm1, %xmm2             /* SR*SL */
    vsubsd %xmm0, %xmm1, %xmm3             /* SR - SL */
    xor  %ecx, %ecx
.LhllL:
    vmovsd FL(%rsp,%rcx,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4             /* SR*F_L */
    vmovsd FR(%rsp,%rcx,8), %xmm5
    vmulsd %xmm0, %xmm5, %xmm5             /* SL*F_R */
    vsubsd %xmm5, %xmm4, %xmm4
    vmovsd UR(%rsp,%rcx,8), %xmm5
    vsubsd UL(%rsp,%rcx,8), %xmm5, %xmm5   /* U_R - U_L */
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vdivsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, FU(%rsp,%rcx,8)
    inc  %rcx
    cmp  $5, %rcx
    jl   .LhllL
    jmp  .Lvisc

.Lzflux:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovups %xmm0, FU(%rsp)
    vmovups %xmm0, FU+16(%rsp)
    vmovsd %xmm0, FU+32(%rsp)
    /* fall through */

/* ============ 4. artificial viscosity (always applied) ============ */
.Lvisc:
    vmovsd -48(%rsi), %xmm0                /* u_A */
    vsubsd 8(%rsi), %xmm0, %xmm0           /* uA - uB = -(uB-uA) */
    vmaxsd kc_zero(%rip), %xmm0, %xmm0
    vmulsd CVISC(%rsp), %xmm0, %xmm0       /* nu */
    imul $40, %rbx, %rax
    add  %r14, %rax                        /* flux of face f = c */
    vmovsd -56(%rsi), %xmm1                /* rhoA */
    vmovsd (%rsi), %xmm2                   /* rhoB */
    vsubsd %xmm2, %xmm1, %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vaddsd FU(%rsp), %xmm3, %xmm3
    vmovsd %xmm3, (%rax)
    vmovsd -48(%rsi), %xmm3                /* uA */
    vmovsd 8(%rsi), %xmm4                  /* uB */
    vmulsd %xmm3, %xmm1, %xmm5             /* rhoA*uA */
    vmulsd %xmm4, %xmm2, %xmm6             /* rhoB*uB */
    vsubsd %xmm6, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vaddsd FU+8(%rsp), %xmm5, %xmm5
    vmovsd %xmm5, 8(%rax)
    vmovsd -40(%rsi), %xmm5                /* vA */
    vmovsd 16(%rsi), %xmm6                 /* vB */
    vmulsd %xmm5, %xmm1, %xmm7
    vmulsd %xmm6, %xmm2, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd %xmm0, %xmm7, %xmm7
    vaddsd FU+16(%rsp), %xmm7, %xmm7
    vmovsd %xmm7, 16(%rax)
    vmovsd -32(%rsi), %xmm5                /* wA */
    vmovsd 24(%rsi), %xmm6                 /* wB */
    vmulsd %xmm5, %xmm1, %xmm7
    vmulsd %xmm6, %xmm2, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd %xmm0, %xmm7, %xmm7
    vaddsd FU+24(%rsp), %xmm7, %xmm7
    vmovsd %xmm7, 24(%rax)
    /* CA, CB energies */
    vmovsd -48(%rsi), %xmm3
    vmulsd %xmm3, %xmm3, %xmm7             /* uA^2 */
    vmovsd -40(%rsi), %xmm3
    vmulsd %xmm3, %xmm3, %xmm8             /* vA^2 */
    vaddsd %xmm8, %xmm7, %xmm7
    vmovsd -32(%rsi), %xmm3
    vmulsd %xmm3, %xmm3, %xmm8             /* wA^2 */
    vaddsd %xmm8, %xmm7, %xmm7
    vmulsd kc_half(%rip), %xmm7, %xmm7
    vmulsd %xmm1, %xmm7, %xmm7             /* *rhoA */
    vaddsd -8(%rsi), %xmm7, %xmm7          /* + reA */
    vmovsd 8(%rsi), %xmm4
    vmulsd %xmm4, %xmm4, %xmm8             /* uB^2 */
    vmovsd 16(%rsi), %xmm4
    vmulsd %xmm4, %xmm4, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmovsd 24(%rsi), %xmm4
    vmulsd %xmm4, %xmm4, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmulsd kc_half(%rip), %xmm8, %xmm8
    vmulsd %xmm2, %xmm8, %xmm8             /* *rhoB */
    vaddsd 48(%rsi), %xmm8, %xmm8          /* + reB */
    vsubsd %xmm8, %xmm7, %xmm7             /* CA - CB */
    vmulsd %xmm0, %xmm7, %xmm7
    vaddsd FU+32(%rsp), %xmm7, %xmm7
    vmovsd %xmm7, 32(%rax)

/* ---------- end of cell: right[] becomes previous, advance ---------- */
.Lnextc:
    vmovups CURR(%rsp), %ymm0
    vmovups %ymm0, PVRL(%rsp)
    vmovsd CURR+32(%rsp), %xmm0
    vmovsd %xmm0, PVRL+32(%rsp)
    vmovsd CURR+40(%rsp), %xmm0
    vmovsd %xmm0, PVRL+40(%rsp)
    vmovsd CURR+48(%rsp), %xmm0
    vmovsd %xmm0, PVRL+48(%rsp)
    add  $56, %rsi
    inc  %rbx
    cmp  %rbp, %rbx
    jle  .Lcell

    add  $512, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size spark_faceflux, .-spark_faceflux

/* ====================== constants ====================== */
    .section .rodata
    .align 32
kc_abs:                       /* |x| mask for vandpd */
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
kc_one:   .double 1.0
kc_zero:  .double 0.0
kc_five:  .double 5.0
kc_sevn:  .double 7.0
kc_elev:  .double 11.0
kc_13:    .double 13.0
kc_12:    .double 12.0
kc_qtr:   .double 0.25
kc_half:  .double 0.5
kc_six:   .double 6.0
kc_tent:  .double 0.1
kc_thty:  .double 0.3
kc_sxty:  .double 0.6
kc_e99:   .double 1e-99
kc_e36:   .double 1e-36
kc_e85:   .double 0.85
kc_e75:   .double 0.75
kc_025:   .double 0.25

    .section .note.GNU-stack,"",@progbits
