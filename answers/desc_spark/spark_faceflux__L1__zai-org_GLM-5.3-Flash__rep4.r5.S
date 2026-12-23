/* spark_faceflux.S
 *
 * WENO5 face reconstruction with flattening, HLL/HLLC Riemann solvers and
 * artificial viscosity.  GNU assembler (AT&T syntax), x86-64 System V.
 * Uses AVX (no AVX-512), no external calls.
 */
    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function

/* ---- stack frame layout (rsp-relative offsets) ---- */
    .set TINY,   0
    .set SDENS,  8
    .set SPRES,  16
    .set CVISC,  24
    .set RL,     32        /* right[c-1]      : 7 doubles (rho,u,v,w,p,gamma,re) */
    .set LL,     96        /* left[c]         : 7 doubles */
    .set RR,     160       /* right[c]        : 7 doubles */
    .set FU,     224       /* Riemann flux F  : 5 doubles */
    .set US,     272       /* HLLC star state : 5 doubles */
    .set UL,     320       /* U_L             : 5 doubles */
    .set UR,     368       /* U_R             : 5 doubles */
    .set FL,     416       /* F_L             : 5 doubles */
    .set FR,     464       /* F_R             : 5 doubles */
    .set CLV,    512
    .set CRV,    520
    .set SLV,    528
    .set SRV,    536
    .set ELV,    544
    .set ERV,    552
    .set QSV,    560
    .set PSV,    568
    .set MFLAT,  576
    .set C13V,   584       /* 13/12 */
    .set DF1,    592       /* 0.85-0.75 */
    .set DF2,    600       /* 0.75-0.25 */
    .set DTR,    608       /* rho_R*(SR-u_R)  */
    .set DTL,    616       /* rho_L*(SL-u_L)  */

spark_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $624, %rsp

    mov  %rdi, %rbp             /* n      */
    mov  %rsi, %r12             /* q      */
    mov  %rdx, %r13             /* shock  */
    mov  %rcx, %r15             /* hybrid */
    mov  %r8,  %r14             /* flux   */
    vmovsd %xmm0, TINY(%rsp)
    vmovsd %xmm1, SDENS(%rsp)
    vmovsd %xmm2, SPRES(%rsp)
    vmovsd %xmm3, CVISC(%rsp)

/* run-time constants (kept as runtime expressions to match the spec) */
    vmovsd kc_e85(%rip), %xmm0
    vsubsd kc_e75(%rip), %xmm0, %xmm0
    vmovsd %xmm0, DF1(%rsp)                 /* 0.85-0.75 */
    vmovsd kc_e75(%rip), %xmm0
    vsubsd kc_qtr(%rip), %xmm0, %xmm0
    vmovsd %xmm0, DF2(%rsp)                 /* 0.75-0.25 */
    vmovsd kc13(%rip), %xmm0
    vdivsd kc12(%rip), %xmm0, %xmm0
    vmovsd %xmm0, C13V(%rsp)                /* 13/12 */

    lea  168(%r12), %rsi        /* &cell c, starting at c = -1 */
    mov  $-1, %rbx

/* ================= main loop: c = -1 .. n ================= */
.Lcell:
/* ---- 1. flattening coefficient flat[c] ---- */
    lea  -56(%rsi), %rdi        /* &cell j, first j = c-1 */
    vmovsd kc_one(%rip), %xmm7  /* m = 1 */
    mov  $3, %eax
.Lflat:
    vmovsd 88(%rdi), %xmm0                   /* p[j+1] */
    vsubsd -24(%rdi), %xmm0, %xmm0
    vandpd kc_abs(%rip), %xmm0, %xmm0        /* d1 = |p[j+1]-p[j-1]| */
    vmovsd 144(%rdi), %xmm1                  /* p[j+2] */
    vsubsd -80(%rdi), %xmm1, %xmm1
    vandpd kc_abs(%rip), %xmm1, %xmm1        /* d2 = |p[j+2]-p[j-2]| */
    vmaxsd kc_e99(%rip), %xmm1, %xmm1        /* max(d2, 1e-99) */
    vdivsd %xmm1, %xmm0, %xmm0               /* beta */
    vmovsd 40(%rdi), %xmm2                   /* gamma[j] */
    vmulsd 32(%rdi), %xmm2, %xmm2            /* gamma[j]*p[j] */
    vmovsd 88(%rdi), %xmm3
    vsubsd -24(%rdi), %xmm3, %xmm3
    vandpd kc_abs(%rip), %xmm3, %xmm3        /* d1 */
    vdivsd %xmm2, %xmm3, %xmm3               /* z = d1/(gamma*p) */
    vmovsd kc_e85(%rip), %xmm4
    vsubsd %xmm0, %xmm4, %xmm4               /* 0.85 - beta */
    vdivsd DF1(%rsp), %xmm4, %xmm4
    vminsd kc_one(%rip), %xmm4, %xmm4
    vmaxsd kc_zero(%rip), %xmm4, %xmm4       /* g */
    vmovsd 64(%rdi), %xmm5                   /* u[j+1] */
    vcomisd -48(%rdi), %xmm5                 /* vs u[j-1] */
    jae  .Lfg1
    vmovsd kc_e75(%rip), %xmm5
    vsubsd %xmm3, %xmm5, %xmm5               /* 0.75 - z */
    vdivsd DF2(%rsp), %xmm5, %xmm5
    vminsd kc_one(%rip), %xmm5, %xmm5
    vmaxsd %xmm5, %xmm4, %xmm4               /* g = max(g, gvel) */
    jmp  .Lfe
.Lfg1:
    vmovsd kc_one(%rip), %xmm4
.Lfe:
    vminsd %xmm4, %xmm7, %xmm7               /* m = min(m, g) */
    add  $56, %rdi
    dec  %eax
    jnz  .Lflat
    vmovsd %xmm7, MFLAT(%rsp)

/* ---- 2. WENO face states, k = 0..6 ---- */
    xor  %edx, %edx                          /* rdx = 8*k */
.Lk:
    vmovsd -112(%rsi,%rdx), %xmm0            /* s0 (cell c-2) */
    vmovsd -56(%rsi,%rdx), %xmm1             /* s1 (cell c-1) */
    vmovsd (%rsi,%rdx), %xmm2                /* s2 (cell c)   */
    vmovsd 56(%rsi,%rdx), %xmm3              /* s3 (cell c+1) */
    vmovsd 112(%rsi,%rdx), %xmm4             /* s4 (cell c+2) */

/* b1 -> xmm5 */
    vaddsd %xmm1, %xmm1, %xmm8               /* 2*s1 */
    vsubsd %xmm8, %xmm0, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9               /* s0-2s1+s2 */
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd C13V(%rsp), %xmm9, %xmm9
    vaddsd %xmm8, %xmm8, %xmm8               /* 4*s1 */
    vaddsd %xmm2, %xmm2, %xmm5
    vaddsd %xmm2, %xmm5, %xmm5               /* 3*s2 */
    vsubsd %xmm8, %xmm5, %xmm5
    vaddsd %xmm0, %xmm5, %xmm5               /* s0-4s1+3s2 */
    vmulsd %xmm5, %xmm5, %xmm5
    vmulsd kc_qtr(%rip), %xmm5, %xmm5
    vaddsd %xmm9, %xmm5, %xmm5               /* b1 */
/* b2 -> xmm6 */
    vaddsd %xmm2, %xmm2, %xmm8               /* 2*s2 */
    vsubsd %xmm8, %xmm1, %xmm8
    vaddsd %xmm3, %xmm8, %xmm8               /* s1-2s2+s3 */
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd C13V(%rsp), %xmm8, %xmm8
    vsubsd %xmm3, %xmm1, %xmm9               /* s1-s3 */
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd kc_qtr(%rip), %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm6               /* b2 */
/* b3 -> xmm7 */
    vaddsd %xmm3, %xmm3, %xmm8               /* 2*s3 */
    vsubsd %xmm8, %xmm2, %xmm8
    vaddsd %xmm4, %xmm8, %xmm8               /* s2-2s3+s4 */
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd C13V(%rsp), %xmm8, %xmm8
    vaddsd %xmm2, %xmm2, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9               /* 3*s2 */
    vaddsd %xmm3, %xmm3, %xmm10
    vaddsd %xmm3, %xmm10, %xmm10             /* 4*s3 */
    vsubsd %xmm10, %xmm9, %xmm9
    vaddsd %xmm4, %xmm9, %xmm9               /* 3s2-4s3+s4 */
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd kc_qtr(%rip), %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm7               /* b3 */

/* tau, c1..c3 */
    vsubsd %xmm7, %xmm5, %xmm8
    vandpd kc_abs(%rip), %xmm8, %xmm8        /* tau = |b1-b3| */
    vaddsd kc_e36(%rip), %xmm5, %xmm9
    vdivsd %xmm9, %xmm8, %xmm9
    vaddsd kc_one(%rip), %xmm9, %xmm9        /* c1 */
    vaddsd kc_e36(%rip), %xmm6, %xmm10
    vdivsd %xmm10, %xmm8, %xmm10
    vaddsd kc_one(%rip), %xmm10, %xmm10      /* c2 */
    vaddsd kc_e36(%rip), %xmm7, %xmm11
    vdivsd %xmm11, %xmm8, %xmm11
    vaddsd kc_one(%rip), %xmm11, %xmm11      /* c3 */

/* right weights, d = (0.1,0.6,0.3) */
    vmulsd kc_t1(%rip), %xmm9, %xmm12
    vmulsd kc_t6(%rip), %xmm10, %xmm13
    vmulsd kc_t3(%rip), %xmm11, %xmm14
    vaddsd %xmm13, %xmm12, %xmm15
    vaddsd %xmm14, %xmm15, %xmm15
    vdivsd %xmm15, %xmm12, %xmm12            /* w1r */
    vdivsd %xmm15, %xmm13, %xmm13            /* w2r */
    vdivsd %xmm15, %xmm14, %xmm14            /* w3r */

/* left weights, d = (0.3,0.6,0.1) */
    vmulsd kc_t3(%rip), %xmm9, %xmm5
    vmulsd kc_t6(%rip), %xmm10, %xmm6
    vmulsd kc_t1(%rip), %xmm11, %xmm7
    vaddsd %xmm6, %xmm5, %xmm15
    vaddsd %xmm7, %xmm15, %xmm15
    vdivsd %xmm15, %xmm5, %xmm5              /* w1l */
    vdivsd %xmm15, %xmm6, %xmm6              /* w2l */
    vdivsd %xmm15, %xmm7, %xmm7              /* w3l */

/* right polynomials, r -> xmm12 */
    vaddsd %xmm0, %xmm0, %xmm8               /* 2*s0 */
    vmulsd kc_sevn(%rip), %xmm1, %xmm15
    vsubsd %xmm15, %xmm8, %xmm8
    vmulsd kc_elev(%rip), %xmm2, %xmm15
    vaddsd %xmm15, %xmm8, %xmm8
    vdivsd kc_six(%rip), %xmm8, %xmm8        /* P1 */
    vmulsd kc_five(%rip), %xmm2, %xmm9
    vsubsd %xmm1, %xmm9, %xmm9
    vaddsd %xmm3, %xmm9, %xmm9
    vaddsd %xmm3, %xmm9, %xmm9
    vdivsd kc_six(%rip), %xmm9, %xmm9        /* P2 */
    vaddsd %xmm2, %xmm2, %xmm10
    vmulsd kc_five(%rip), %xmm3, %xmm15
    vaddsd %xmm15, %xmm10, %xmm10
    vsubsd %xmm4, %xmm10, %xmm10
    vdivsd kc_six(%rip), %xmm10, %xmm10      /* P3 */
    vmulsd %xmm8, %xmm12, %xmm12
    vmulsd %xmm9, %xmm13, %xmm13
    vmulsd %xmm10, %xmm14, %xmm14
    vaddsd %xmm13, %xmm12, %xmm12
    vaddsd %xmm14, %xmm12, %xmm12            /* r */

/* left polynomials, l -> xmm5 */
    vmulsd kc_five(%rip), %xmm1, %xmm8
    vsubsd %xmm0, %xmm8, %xmm8
    vaddsd %xmm2, %xmm8, %xmm8
    vaddsd %xmm2, %xmm8, %xmm8
    vdivsd kc_six(%rip), %xmm8, %xmm8        /* Q1 */
    vaddsd %xmm1, %xmm1, %xmm9
    vmulsd kc_five(%rip), %xmm2, %xmm10
    vaddsd %xmm9, %xmm10, %xmm10
    vsubsd %xmm3, %xmm10, %xmm10
    vdivsd kc_six(%rip), %xmm10, %xmm10      /* Q2 */
    vmulsd kc_elev(%rip), %xmm2, %xmm9
    vmulsd kc_sevn(%rip), %xmm3, %xmm11
    vsubsd %xmm11, %xmm9, %xmm9
    vaddsd %xmm4, %xmm9, %xmm9
    vaddsd %xmm4, %xmm9, %xmm9
    vdivsd kc_six(%rip), %xmm9, %xmm9        /* Q3 */
    vmulsd %xmm8, %xmm5, %xmm5
    vmulsd %xmm10, %xmm6, %xmm6
    vmulsd %xmm9, %xmm7, %xmm7
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5               /* l */

/* flattening blend: x = f*x + (1-f)*s2 */
    vmovsd MFLAT(%rsp), %xmm11
    vmulsd %xmm12, %xmm11, %xmm13            /* f*r */
    vmovsd kc_one(%rip), %xmm14
    vsubsd %xmm11, %xmm14, %xmm14            /* 1-f */
    vmulsd %xmm2, %xmm14, %xmm14             /* (1-f)*s2 */
    vaddsd %xmm14, %xmm13, %xmm13            /* r */
    vmulsd %xmm5, %xmm11, %xmm15             /* f*l */
    vaddsd %xmm14, %xmm15, %xmm15            /* l */

/* monotonicity clip: if (r-s2)*(s2-l) <= 0 -> r = l = s2 */
    vsubsd %xmm2, %xmm13, %xmm12             /* r - s2 */
    vsubsd %xmm15, %xmm2, %xmm14             /* s2 - l */
    vmulsd %xmm14, %xmm12, %xmm12
    vcomisd kc_zero(%rip), %xmm12
    ja   .Lkst
    vmovapd %xmm2, %xmm13
    vmovapd %xmm2, %xmm15
.Lkst:
    vmovsd %xmm13, RR(%rsp,%rdx)
    vmovsd %xmm15, LL(%rsp,%rdx)
    add  $8, %rdx
    cmp  $56, %rdx
    jl   .Lk

/* floors: rho and p in left[c] and right[c] */
    vmovsd RR(%rsp), %xmm0
    vmaxsd SDENS(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, RR(%rsp)
    vmovsd LL(%rsp), %xmm0
    vmaxsd SDENS(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, LL(%rsp)
    vmovsd RR+32(%rsp), %xmm0
    vmaxsd SPRES(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, RR+32(%rsp)
    vmovsd LL+32(%rsp), %xmm0
    vmaxsd SPRES(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, LL+32(%rsp)

/* ---- 3. Riemann flux for face f = c (L = right[c-1], R = left[c]) ---- */
    test %rbx, %rbx
    js   .Ladv

    vmovsd RL(%rsp), %xmm0                   /* rho_L */
    vcomisd kc_zero(%rip), %xmm0
    jbe  .Ltk2
    vcomisd TINY(%rsp), %xmm0
    jb   .Lzf
.Ltk2:
    vmovsd LL(%rsp), %xmm0                   /* rho_R */
    vcomisd kc_zero(%rip), %xmm0
    jbe  .Ltk3
    vcomisd TINY(%rsp), %xmm0
    jb   .Lzf
.Ltk3:
    vmovsd RL+32(%rsp), %xmm0                /* p_L */
    vcomisd kc_zero(%rip), %xmm0
    jbe  .Ltk4
    vcomisd TINY(%rsp), %xmm0
    jb   .Lzf
.Ltk4:
    vmovsd LL+32(%rsp), %xmm0                /* p_R */
    vcomisd kc_zero(%rip), %xmm0
    jbe  .Lrt
    vcomisd TINY(%rsp), %xmm0
    jb   .Lzf
.Lrt:
/* sound speeds */
    vmovsd RL+40(%rsp), %xmm0                /* gamma_L */
    vmulsd RL+32(%rsp), %xmm0, %xmm0         /* *p_L */
    vdivsd RL(%rsp), %xmm0, %xmm0            /* /rho_L */
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, CLV(%rsp)
    vmovsd LL+40(%rsp), %xmm0                /* gamma_R */
    vmulsd LL+32(%rsp), %xmm0, %xmm0
    vdivsd LL(%rsp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, CRV(%rsp)
/* SL, SR */
    vmovsd RL+8(%rsp), %xmm1                 /* u_L */
    vmovsd LL+8(%rsp), %xmm2                 /* u_R */
    vsubsd CLV(%rsp), %xmm1, %xmm3           /* u_L - c_L */
    vsubsd CRV(%rsp), %xmm2, %xmm4           /* u_R - c_R */
    vminsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, SLV(%rsp)
    vaddsd CLV(%rsp), %xmm1, %xmm3
    vaddsd CRV(%rsp), %xmm2, %xmm4
    vmaxsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, SRV(%rsp)
/* E_L, E_R */
    vmovsd RL+8(%rsp), %xmm1
    vmulsd %xmm1, %xmm1, %xmm5
    vmovsd RL+16(%rsp), %xmm2
    vmulsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd RL+24(%rsp), %xmm2
    vmulsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd kc_half(%rip), %xmm5, %xmm6
    vmulsd RL(%rsp), %xmm6, %xmm6
    vaddsd RL+48(%rsp), %xmm6, %xmm6
    vmovsd %xmm6, ELV(%rsp)
    vmovsd %xmm6, UL+32(%rsp)
    vmovsd LL+8(%rsp), %xmm1
    vmulsd %xmm1, %xmm1, %xmm5
    vmovsd LL+16(%rsp), %xmm2
    vmulsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd LL+24(%rsp), %xmm2
    vmulsd %xmm2, %xmm2, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmulsd kc_half(%rip), %xmm5, %xmm6
    vmulsd LL(%rsp), %xmm6, %xmm6
    vaddsd LL+48(%rsp), %xmm6, %xmm6
    vmovsd %xmm6, ERV(%rsp)
    vmovsd %xmm6, UR+32(%rsp)
/* U_L, F_L */
    vmovsd RL(%rsp), %xmm7                   /* rho_L */
    vmovsd %xmm7, UL(%rsp)
    vmulsd RL+8(%rsp), %xmm7, %xmm8
    vmovsd %xmm8, UL+8(%rsp)
    vmulsd RL+16(%rsp), %xmm7, %xmm8
    vmovsd %xmm8, UL+16(%rsp)
    vmulsd RL+24(%rsp), %xmm7, %xmm8
    vmovsd %xmm8, UL+24(%rsp)

    vmovsd RL+8(%rsp), %xmm9                 /* u_L */
    vmulsd %xmm9, %xmm7, %xmm8               /* rho_L*u_L */
    vmovsd %xmm8, FL(%rsp)
    vmulsd %xmm9, %xmm8, %xmm10
    vaddsd RL+32(%rsp), %xmm10, %xmm10
    vmovsd %xmm10, FL+8(%rsp)
    vmovsd RL+16(%rsp), %xmm10
    vmulsd %xmm8, %xmm10, %xmm10
    vmovsd %xmm10, FL+16(%rsp)
    vmovsd RL+24(%rsp), %xmm10
    vmulsd %xmm8, %xmm10, %xmm10
    vmovsd %xmm10, FL+24(%rsp)
    vmovsd ELV(%rsp), %xmm10
    vaddsd RL+32(%rsp), %xmm10, %xmm10
    vmulsd %xmm9, %xmm10, %xmm10
    vmovsd %xmm10, FL+32(%rsp)
/* U_R, F_R */
    vmovsd LL(%rsp), %xmm7                   /* rho_R */
    vmovsd %xmm7, UR(%rsp)
    vmulsd LL+8(%rsp), %xmm7, %xmm8
    vmovsd %xmm8, UR+8(%rsp)
    vmulsd LL+16(%rsp), %xmm7, %xmm8
    vmovsd %xmm8, UR+16(%rsp)
    vmulsd LL+24(%rsp), %xmm7, %xmm8
    vmovsd %xmm8, UR+24(%rsp)

    vmovsd LL+8(%rsp), %xmm9                 /* u_R */
    vmulsd %xmm9, %xmm7, %xmm8
    vmovsd %xmm8, FR(%rsp)
    vmulsd %xmm9, %xmm8, %xmm10
    vaddsd LL+32(%rsp), %xmm10, %xmm10
    vmovsd %xmm10, FR+8(%rsp)
    vmovsd LL+16(%rsp), %xmm10
    vmulsd %xmm8, %xmm10, %xmm10
    vmovsd %xmm10, FR+16(%rsp)
    vmovsd LL+24(%rsp), %xmm10
    vmulsd %xmm8, %xmm10, %xmm10
    vmovsd %xmm10, FR+24(%rsp)
    vmovsd ERV(%rsp), %xmm10
    vaddsd LL+32(%rsp), %xmm10, %xmm10
    vmulsd %xmm9, %xmm10, %xmm10
    vmovsd %xmm10, FR+32(%rsp)

/* solver selection */
    test %r15, %r15
    jz   .Lnh
    cmpq $0, (%r13,%rbx,8)                   /* shock of cell f-1 */
    jne  .Lhll
    cmpq $0, 8(%r13,%rbx,8)                  /* shock of cell f */
    jne  .Lhll
.Lnh:
    vmovsd SLV(%rsp), %xmm0
    vcomisd kc_zero(%rip), %xmm0
    jae  .LfL                                /* SL >= 0 -> F_L */
    jmp  .Lhllc

/* HLL (hybrid) */
.Lhll:
    vmovsd SLV(%rsp), %xmm0
    vcomisd kc_zero(%rip), %xmm0
    ja   .LfL                                /* SL > 0 -> F_L */
    vmovsd SRV(%rsp), %xmm1
    vcomisd kc_zero(%rip), %xmm1
    jb   .LfR                                /* SR < 0 -> F_R */
    vmulsd %xmm0, %xmm1, %xmm2               /* SR*SL */
    vsubsd %xmm0, %xmm1, %xmm3               /* SR - SL */
    xor  %ecx, %ecx
.LhllL:
    vmovsd FL(%rsp,%rcx,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4               /* SR*F_L */
    vmovsd FR(%rsp,%rcx,8), %xmm5
    vmulsd %xmm0, %xmm5, %xmm5               /* SL*F_R */
    vsubsd %xmm5, %xmm4, %xmm4
    vmovsd UR(%rsp,%rcx,8), %xmm5
    vsubsd UL(%rsp,%rcx,8), %xmm5, %xmm5     /* U_R - U_L */
    vmulsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vdivsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, FU(%rsp,%rcx,8)
    inc  %rcx
    cmp  $5, %rcx
    jl   .LhllL
    jmp  .Lvisc

/* HLLC */
.Lhllc:
    vmovsd SRV(%rsp), %xmm0
    vsubsd LL+8(%rsp), %xmm0, %xmm0          /* SR - u_R */
    vmovsd LL(%rsp), %xmm1                   /* rho_R */
    vmulsd LL+8(%rsp), %xmm1, %xmm2          /* rho_R*u_R */
    vmulsd %xmm0, %xmm2, %xmm2               /* rho_R*u_R*(SR-u_R) */
    vmulsd %xmm1, %xmm0, %xmm0               /* rho_R*(SR-u_R) */
    vmovsd %xmm0, DTR(%rsp)
    vmovsd SLV(%rsp), %xmm0
    vsubsd RL+8(%rsp), %xmm0, %xmm0          /* SL - u_L */
    vmovsd RL(%rsp), %xmm1                   /* rho_L */
    vmulsd RL+8(%rsp), %xmm1, %xmm3          /* rho_L*u_L */
    vmulsd %xmm0, %xmm3, %xmm3               /* rho_L*u_L*(SL-uL) */
    vmulsd %xmm1, %xmm0, %xmm0               /* rho_L*(SL-u_L) */
    vmovsd %xmm0, DTL(%rsp)
    vsubsd %xmm3, %xmm2, %xmm2               /* rho_R*u_R*(SR-uR) - rho_L*u_L*(SL-uL) */
    vaddsd RL+32(%rsp), %xmm2, %xmm2         /* + p_L */
    vsubsd LL+32(%rsp), %xmm2, %xmm2         /* - p_R */
    vmovsd DTR(%rsp), %xmm3
    vsubsd DTL(%rsp), %xmm3, %xmm3           /* denominator */
    vdivsd %xmm3, %xmm2, %xmm2               /* qs */
    vmovsd %xmm2, QSV(%rsp)
    vsubsd RL+8(%rsp), %xmm2, %xmm0          /* qs - u_L */
    vmulsd DTL(%rsp), %xmm0, %xmm0           /* rho_L*(SL-u_L)*(qs-u_L) */
    vaddsd RL+32(%rsp), %xmm0, %xmm0         /* + p_L */
    vmovsd %xmm0, PSV(%rsp)                  /* ps */
    vcomisd kc_zero(%rip), %xmm2             /* qs >= 0 ? */
    jae  .LsL
    vmovsd SRV(%rsp), %xmm0
    vcomisd kc_zero(%rip), %xmm0             /* SR >= 0 ? */
    jae  .LsR
    jmp  .LfR

.LsL:
    vmovsd SLV(%rsp), %xmm0                  /* S */
    vmovsd RL(%rsp), %xmm1                   /* rho_K */
    vmovsd RL+8(%rsp), %xmm2                 /* u_K */
    vmovsd RL+16(%rsp), %xmm3                /* v_K */
    vmovsd RL+24(%rsp), %xmm4                /* w_K */
    vmovsd RL+32(%rsp), %xmm5                /* p_K */
    vmovsd ELV(%rsp), %xmm6                  /* E_K */
    lea  UL(%rsp), %r11                      /* U_K */
    lea  FL(%rsp), %rax                      /* F_K */
    jmp  .Lstar
.LsR:
    vmovsd SRV(%rsp), %xmm0
    vmovsd LL(%rsp), %xmm1
    vmovsd LL+8(%rsp), %xmm2
    vmovsd LL+16(%rsp), %xmm3
    vmovsd LL+24(%rsp), %xmm4
    vmovsd LL+32(%rsp), %xmm5
    vmovsd ERV(%rsp), %xmm6
    lea  UR(%rsp), %r11
    lea  FR(%rsp), %rax
.Lstar:
    vsubsd QSV(%rsp), %xmm0, %xmm7           /* d = S - qs */
    vsubsd %xmm2, %xmm0, %xmm8               /* S - u_K */
    vmulsd %xmm1, %xmm8, %xmm8               /* rho_K*(S-u_K) */
    vdivsd %xmm7, %xmm8, %xmm8               /* Us0 */
    vmovsd %xmm8, US(%rsp)
    vmulsd QSV(%rsp), %xmm8, %xmm9           /* Us1 = Us0*qs */
    vmovsd %xmm9, US+8(%rsp)
    vmulsd %xmm3, %xmm8, %xmm9               /* Us2 = Us0*v_K */
    vmovsd %xmm9, US+16(%rsp)
    vmulsd %xmm4, %xmm8, %xmm9               /* Us3 = Us0*w_K */
    vmovsd %xmm9, US+24(%rsp)
    vmulsd %xmm6, %xmm8, %xmm9               /* E_K*(S-u_K) */
    vdivsd %xmm7, %xmm9, %xmm9
    vmovsd PSV(%rsp), %xmm10
    vmulsd QSV(%rsp), %xmm10, %xmm10         /* ps*qs */
    vmulsd %xmm2, %xmm5, %xmm11              /* u_K*p_K */
    vsubsd %xmm11, %xmm10, %xmm10
    vdivsd %xmm7, %xmm10, %xmm10
    vaddsd %xmm10, %xmm9, %xmm9              /* Us4 */
    vmovsd %xmm9, US+32(%rsp)
    xor  %ecx, %ecx
.Lstl:
    vmovsd US(%rsp,%rcx,8), %xmm12
    vsubsd (%r11,%rcx,8), %xmm12, %xmm12     /* Us - U_K */
    vmulsd %xmm0, %xmm12, %xmm12             /* *S */
    vaddsd (%rax,%rcx,8), %xmm12, %xmm12     /* + F_K */
    vmovsd %xmm12, FU(%rsp,%rcx,8)
    inc  %rcx
    cmp  $5, %rcx
    jl   .Lstl
    jmp  .Lvisc

.LfL:
    vmovups FL(%rsp), %ymm0
    vmovups %ymm0, FU(%rsp)
    vmovsd FL+32(%rsp), %xmm0
    vmovsd %xmm0, FU+32(%rsp)
    jmp  .Lvisc
.LfR:
    vmovups FR(%rsp), %ymm0
    vmovups %ymm0, FU(%rsp)
    vmovsd FR+32(%rsp), %xmm0
    vmovsd %xmm0, FU+32(%rsp)
    jmp  .Lvisc
.Lzf:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovups %xmm0, FU(%rsp)
    vmovups %xmm0, FU+16(%rsp)
    vmovsd %xmm0, FU+32(%rsp)
    /* fall through */

/* ---- 4. artificial viscosity (always applied) ---- */
.Lvisc:
    vmovsd -48(%rsi), %xmm0                  /* u_A */
    vsubsd 8(%rsi), %xmm0, %xmm0             /* -(u_B - u_A) */
    vmaxsd kc_zero(%rip), %xmm0, %xmm0
    vmulsd CVISC(%rsp), %xmm0, %xmm0         /* nu */
    imul $40, %rbx, %rax
    add  %r14, %rax                          /* flux of face f = c */
    vmovsd -56(%rsi), %xmm1                  /* rho_A */
    vmovsd (%rsi), %xmm2                     /* rho_B */
    vsubsd %xmm2, %xmm1, %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vaddsd FU(%rsp), %xmm3, %xmm3
    vmovsd %xmm3, (%rax)
    vmovsd -48(%rsi), %xmm3                  /* u_A */
    vmovsd 8(%rsi), %xmm4                    /* u_B */
    vmulsd %xmm3, %xmm1, %xmm5
    vmulsd %xmm4, %xmm2, %xmm6
    vsubsd %xmm6, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vaddsd FU+8(%rsp), %xmm5, %xmm5
    vmovsd %xmm5, 8(%rax)
    vmovsd -40(%rsi), %xmm3                  /* v_A */
    vmovsd 16(%rsi), %xmm4                   /* v_B */
    vmulsd %xmm3, %xmm1, %xmm5
    vmulsd %xmm4, %xmm2, %xmm6
    vsubsd %xmm6, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vaddsd FU+16(%rsp), %xmm5, %xmm5
    vmovsd %xmm5, 16(%rax)
    vmovsd -32(%rsi), %xmm3                  /* w_A */
    vmovsd 24(%rsi), %xmm4                   /* w_B */
    vmulsd %xmm3, %xmm1, %xmm5
    vmulsd %xmm4, %xmm2, %xmm6
    vsubsd %xmm6, %xmm5, %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vaddsd FU+24(%rsp), %xmm5, %xmm5
    vmovsd %xmm5, 24(%rax)
    /* energies of A (cell c-1) and B (cell c) */
    vmovsd -48(%rsi), %xmm3
    vmulsd %xmm3, %xmm3, %xmm7               /* u_A^2 */
    vmovsd -40(%rsi), %xmm3
    vmulsd %xmm3, %xmm3, %xmm8               /* v_A^2 */
    vaddsd %xmm8, %xmm7, %xmm7
    vmovsd -32(%rsi), %xmm3
    vmulsd %xmm3, %xmm3, %xmm8               /* w_A^2 */
    vaddsd %xmm8, %xmm7, %xmm7
    vmulsd kc_half(%rip), %xmm7, %xmm7
    vmulsd %xmm1, %xmm7, %xmm7               /* *rho_A */
    vaddsd -8(%rsi), %xmm7, %xmm7            /* + re_A */
    vmovsd 8(%rsi), %xmm4
    vmulsd %xmm4, %xmm4, %xmm8               /* u_B^2 */
    vmovsd 16(%rsi), %xmm4
    vmulsd %xmm4, %xmm4, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmovsd 24(%rsi), %xmm4
    vmulsd %xmm4, %xmm4, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmulsd kc_half(%rip), %xmm8, %xmm8
    vmulsd %xmm2, %xmm8, %xmm8               /* *rho_B */
    vaddsd 48(%rsi), %xmm8, %xmm8            /* + re_B */
    vsubsd %xmm8, %xmm7, %xmm7               /* C_A4 - C_B4 */
    vmulsd %xmm0, %xmm7, %xmm7
    vaddsd FU+32(%rsp), %xmm7, %xmm7
    vmovsd %xmm7, 32(%rax)

/* ---- advance: right[c] becomes the L state of the next face ---- */
.Ladv:
    vmovups RR(%rsp), %ymm0
    vmovups %ymm0, RL(%rsp)
    vmovsd RR+32(%rsp), %xmm0
    vmovsd %xmm0, RL+32(%rsp)
    vmovsd RR+40(%rsp), %xmm0
    vmovsd %xmm0, RL+40(%rsp)
    vmovsd RR+48(%rsp), %xmm0
    vmovsd %xmm0, RL+48(%rsp)
    add  $56, %rsi
    inc  %rbx
    cmp  %rbp, %rbx
    jle  .Lcell

    add  $624, %rsp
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
kc13:     .double 13.0
kc12:     .double 12.0
kc_qtr:   .double 0.25
kc_half:  .double 0.5
kc_six:   .double 6.0
kc_t1:    .double 0.1
kc_t3:    .double 0.3
kc_t6:    .double 0.6
kc_e99:   .double 1e-99
kc_e36:   .double 1e-36
kc_e85:   .double 0.85
kc_e75:   .double 0.75

    .section .note.GNU-stack,"",@progbits
