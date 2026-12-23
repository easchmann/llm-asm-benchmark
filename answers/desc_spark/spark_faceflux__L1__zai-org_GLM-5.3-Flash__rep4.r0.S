/* spark_faceflux.S -- PPM/WENO face flux with flattening, approximate
 * Riemann solvers (HLL / HLLC) and artificial viscosity.
 * GNU assembler, AT&T syntax, x86-64 System V. Uses AVX (128-bit scalar). */

    .text
    .globl  spark_faceflux
    .type   spark_faceflux, @function

/* stack frame offsets */
    .set TINY,   0
    .set SDENS,  8
    .set SPRES,  16
    .set CVISC,  24
    .set PREVR,  32      /* right[] of previous cell (7 doubles) */
    .set CURL,   88      /* left[]  of current cell  (7 doubles) */
    .set CURR,   144     /* right[] of current cell  (7 doubles) */
    .set MFLAT,  200     /* flattening coefficient of current cell */
    .set ULA,    208     /* U_L (5 doubles) */
    .set FLA,    248     /* F_L (5 doubles) */
    .set URA,    288     /* U_R (5 doubles) */
    .set FRA,    328     /* F_R (5 doubles) */
    .set FRES,   368     /* resulting flux F (5 doubles) */
    .set SLV,    408
    .set SRV,    416
    .set QSV,    424
    .set PSV,    432
    .set SSTAT,  440
    .set EL,     448
    .set ER,     456
    .set D85,    464     /* 0.85-0.75 */
    .set DF2,    472     /* 0.75-0.25 */
    .set K13,    480     /* 13/12 */

spark_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $496, %rsp

/* rbp=n  r12=q  r13=shock  r14=flux  r15=hybrid  rbx=cell index c  rsi=cell base */
    mov  %rdi, %rbp
    mov  %rsi, %r12
    mov  %rdx, %r13
    mov  %rcx, %r15
    mov  %r8,  %r14
    vmovsd %xmm0, TINY(%rsp)
    vmovsd %xmm1, SDENS(%rsp)
    vmovsd %xmm2, SPRES(%rsp)
    vmovsd %xmm3, CVISC(%rsp)

/* precompute constant expressions exactly as written */
    vmovsd kc_e85(%rip), %xmm0
    vsubsd kc_e75(%rip), %xmm0, %xmm0        /* 0.85 - 0.75 */
    vmovsd %xmm0, D85(%rsp)
    vmovsd kc_e75(%rip), %xmm0
    vsubsd kc_025(%rip), %xmm0, %xmm0        /* 0.75 - 0.25 */
    vmovsd %xmm0, DF2(%rsp)
    vmovsd kc_13(%rip), %xmm0
    vdivsd kc_12(%rip), %xmm0, %xmm0         /* 13/12 */
    vmovsd %xmm0, K13(%rsp)

    lea  168(%r12), %rsi        /* base of cell c = -1 */
    mov  $-1, %rbx

/* ========================= cell loop ========================= */
.Lcell:
/* ---------- 1. flattening coefficient (xmm7 = m) ---------- */
    lea  -56(%rsi), %rdi        /* base of cell c+j, j = -1 first */
    mov  $3, %eax
    vmovsd kc_one(%rip), %xmm7
.Lflat:
    vmovsd 88(%rdi), %xmm0                   /* p[j+1] */
    vsubsd -24(%rdi), %xmm0, %xmm0           /* - p[j-1] */
    vandpd kc_abs(%rip), %xmm0, %xmm0        /* d1 */
    vmovsd 144(%rdi), %xmm1                  /* p[j+2] */
    vsubsd -80(%rdi), %xmm1, %xmm1           /* - p[j-2] */
    vandpd kc_abs(%rip), %xmm1, %xmm1        /* d2 */
    vmaxsd kc_e99(%rip), %xmm1, %xmm1        /* max(d2,1e-99) */
    vdivsd %xmm1, %xmm0, %xmm0               /* beta */
    vmovsd 40(%rdi), %xmm2                   /* gamma[j] */
    vmulsd 32(%rdi), %xmm2, %xmm2            /* gamma[j]*p[j] */
    vmovsd 88(%rdi), %xmm3                   /* d1 again */
    vsubsd -24(%rdi), %xmm3, %xmm3
    vandpd kc_abs(%rip), %xmm3, %xmm3
    vdivsd %xmm2, %xmm3, %xmm3               /* z */
    vmovsd kc_e85(%rip), %xmm4
    vsubsd %xmm0, %xmm4, %xmm4               /* 0.85 - beta */
    vdivsd D85(%rsp), %xmm4, %xmm4           /* /(0.85-0.75) */
    vminsd kc_one(%rip), %xmm4, %xmm4
    vmaxsd kc_zero(%rip), %xmm4, %xmm4       /* g */
    vmovsd 64(%rdi), %xmm5                   /* u[j+1] */
    vcomisd -48(%rdi), %xmm5                 /* cmp u[j+1], u[j-1] */
    jb   .Lfvel
    vmovsd kc_one(%rip), %xmm4               /* else: g = 1 */
    jmp  .Lfend
.Lfvel:
    vmovsd kc_e75(%rip), %xmm5
    vsubsd %xmm3, %xmm5, %xmm5               /* 0.75 - z */
    vdivsd DF2(%rsp), %xmm5, %xmm5           /* /(0.75-0.25) */
    vminsd kc_one(%rip), %xmm5, %xmm5
    vmaxsd kc_zero(%rip), %xmm5, %xmm5
    vmaxsd %xmm5, %xmm4, %xmm4               /* g = max(g, gvel) */
.Lfend:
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
    vaddsd %xmm1, %xmm1, %xmm5
    vsubsd %xmm5, %xmm0, %xmm6
    vaddsd %xmm2, %xmm6, %xmm6           /* t1 = s0-2s1+s2 */
    vmulsd %xmm6, %xmm6, %xmm6
    vmulsd K13(%rsp), %xmm6, %xmm6       /* 13/12 * t1^2 */
    vaddsd %xmm1, %xmm1, %xmm7
    vaddsd %xmm7, %xmm7, %xmm7           /* 4s1 */
    vaddsd %xmm2, %xmm2, %xmm5
    vaddsd %xmm2, %xmm5, %xmm5           /* 3s2 */
    vsubsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm0, %xmm5, %xmm5           /* u1 = s0-4s1+3s2 */
    vmulsd %xmm5, %xmm5, %xmm5
    vmulsd kc_025(%rip), %xmm5, %xmm5
    vaddsd %xmm6, %xmm5, %xmm5           /* b1 */

/* b2 -> xmm6 */
    vaddsd %xmm2, %xmm2, %xmm7
    vsubsd %xmm7, %xmm1, %xmm7
    vaddsd %xmm3, %xmm7, %xmm7           /* t2 */
    vmulsd %xmm7, %xmm7, %xmm7
    vmulsd K13(%rsp), %xmm7, %xmm7
    vsubsd %xmm3, %xmm1, %xmm8
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd kc_025(%rip), %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm6           /* b2 */

/* b3 -> xmm7 */
    vaddsd %xmm3, %xmm3, %xmm8
    vsubsd %xmm8, %xmm2, %xmm8
    vaddsd %xmm4, %xmm8, %xmm8           /* t3 */
    vmulsd %xmm8, %xmm8, %xmm8
    vmulsd K13(%rsp), %xmm8, %xmm8
    vaddsd %xmm2, %xmm2, %xmm9
    vaddsd %xmm2, %xmm9, %xmm9           /* 3s2 */
    vaddsd %xmm3, %xmm3, %xmm10
    vaddsd %xmm3, %xmm10, %xmm10         /* 4s3 */
    vsubsd %xmm10, %xmm9, %xmm9
    vaddsd %xmm4, %xmm9, %xmm9           /* u3 */
    vmulsd %xmm9, %xmm9, %xmm9
    vmulsd kc_025(%rip), %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm7           /* b3 */

/* tau -> xmm8 ; ck -> xmm9,10,11 */
    vsubsd %xmm7, %xmm5, %xmm8
    vandpd kc_abs(%rip), %xmm8, %xmm8
    vaddsd kc_e36(%rip), %xmm5, %xmm9
    vdivsd %xmm9, %xmm8, %xmm9
    vaddsd kc_one(%rip), %xmm9, %xmm9    /* c1 */
    vaddsd kc_e36(%rip), %xmm6, %xmm10
    vdivsd %xmm10, %xmm8, %xmm10
    vaddsd kc_one(%rip), %xmm10, %xmm10  /* c2 */
    vaddsd kc_e36(%rip), %xmm7, %xmm11
    vdivsd %xmm11, %xmm8, %xmm11
    vaddsd kc_one(%rip), %xmm11, %xmm11  /* c3 */

/* right weights (0.1,0.6,0.3) -> xmm12,13,14 ; left weights (0.3,0.6,0.1) -> xmm5,6,7 */
    vmulsd kc_tent(%rip), %xmm9, %xmm12
    vmulsd kc_sxt(%rip), %xmm10, %xmm13
    vmulsd kc_thr(%rip), %xmm11, %xmm14
    vaddsd %xmm13, %xmm12, %xmm15
    vaddsd %xmm14, %xmm15, %xmm15        /* Sr */
    vdivsd %xmm15, %xmm12, %xmm12        /* w1r */
    vdivsd %xmm15, %xmm13, %xmm13        /* w2r */
    vdivsd %xmm15, %xmm14, %xmm14        /* w3r */
    vmulsd kc_thr(%rip), %xmm9, %xmm5
    vmulsd kc_sxt(%rip), %xmm10, %xmm6
    vmulsd kc_tent(%rip), %xmm11, %xmm7
    vaddsd %xmm6, %xmm5, %xmm15
    vaddsd %xmm7, %xmm15, %xmm15         /* Sl */
    vdivsd %xmm15, %xmm5, %xmm5          /* w1l */
    vdivsd %xmm15, %xmm6, %xmm6          /* w2l */
    vdivsd %xmm15, %xmm7, %xmm7          /* w3l */

/* right polynomials -> xmm8,9,10 */
    vmulsd kc_two(%rip), %xmm0, %xmm8
    vmulsd kc_sev(%rip), %xmm1, %xmm15
    vsubsd %xmm15, %xmm8, %xmm8
    vmulsd kc_elev(%rip), %xmm2, %xmm15
    vaddsd %xmm15, %xmm8, %xmm8
    vdivsd kc_six(%rip), %xmm8, %xmm8    /* P1r */
    vmulsd kc_fiv(%rip), %xmm2, %xmm9
    vsubsd %xmm1, %xmm9, %xmm9
    vaddsd %xmm3, %xmm9, %xmm9
    vaddsd %xmm3, %xmm9, %xmm9
    vdivsd kc_six(%rip), %xmm9, %xmm9    /* P2r */
    vaddsd %xmm2, %xmm2, %xmm10
    vmulsd kc_fiv(%rip), %xmm3, %xmm15
    vaddsd %xmm15, %xmm10, %xmm10
    vsubsd %xmm4, %xmm10, %xmm10
    vdivsd kc_six(%rip), %xmm10, %xmm10  /* P3r */
/* r -> xmm12 */
    vmulsd %xmm8, %xmm12, %xmm12
    vmulsd %xmm9, %xmm13, %xmm13
    vmulsd %xmm10, %xmm14, %xmm14
    vaddsd %xmm13, %xmm12, %xmm12
    vaddsd %xmm14, %xmm12, %xmm12

/* left polynomials -> xmm8,9,10 */
    vmulsd kc_fiv(%rip), %xmm1, %xmm8
    vsubsd %xmm0, %xmm8, %xmm8
    vaddsd %xmm2, %xmm8, %xmm8
    vaddsd %xmm2, %xmm8, %xmm8
    vdivsd kc_six(%rip), %xmm8, %xmm8    /* Q1 */
    vmulsd kc_fiv(%rip), %xmm2, %xmm9
    vaddsd %xmm1, %xmm1, %xmm15
    vaddsd %xmm15, %xmm9, %xmm9
    vsubsd %xmm3, %xmm9, %xmm9
    vdivsd kc_six(%rip), %xmm9, %xmm9    /* Q2 */
    vmulsd kc_elev(%rip), %xmm2, %xmm10
    vmulsd kc_sev(%rip), %xmm3, %xmm15
    vsubsd %xmm15, %xmm10, %xmm10
    vaddsd %xmm4, %xmm10, %xmm10
    vaddsd %xmm4, %xmm10, %xmm10
    vdivsd kc_six(%rip), %xmm10, %xmm10  /* Q3 */
/* l -> xmm5 */
    vmulsd %xmm8, %xmm5, %xmm5
    vmulsd %xmm9, %xmm6, %xmm6
    vmulsd %xmm10, %xmm7, %xmm7
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm7, %xmm5, %xmm5

/* flattening blend: x = f*x + (1-f)*s2 */
    vmovsd MFLAT(%rsp), %xmm11
    vmulsd %xmm12, %xmm11, %xmm13
    vmovsd kc_one(%rip), %xmm14
    vsubsd %xmm11, %xmm14, %xmm14
    vmulsd %xmm2, %xmm14, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13        /* r */
    vmulsd %xmm5, %xmm11, %xmm15
    vmovsd kc_one(%rip), %xmm14
    vsubsd %xmm11, %xmm14, %xmm14
    vmulsd %xmm2, %xmm14, %xmm14
    vaddsd %xmm14, %xmm15, %xmm15        /* l */

/* monotonicity clip: if (r-s2)*(s2-l) <= 0 then r = l = s2 */
    vsubsd %xmm2, %xmm13, %xmm12         /* r - s2 */
    vsubsd %xmm15, %xmm2, %xmm14         /* s2 - l */
    vmulsd %xmm14, %xmm12, %xmm12
    vcomisd kc_zero(%rip), %xmm12
    ja   .Lstorek
    vmovsd %xmm2, %xmm13
    vmovsd %xmm2, %xmm15
.Lstorek:
    vmovsd %xmm13, CURR(%rsp,%rdx)
    vmovsd %xmm15, CURL(%rsp,%rdx)
    add  $8, %rdx
    cmp  $56, %rdx
    jl   .Lwenk

/* floors on rho (k=0) and p (k=4) in left[] and right[] */
    vmovsd CURR(%rsp), %xmm0
    vmaxsd SDENS(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, CURR(%rsp)
    vmovsd CURL(%rsp), %xmm0
    vmaxsd SDENS(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, CURL(%rsp)
    vmovsd CURR+32(%rsp), %xmm0
    vmaxsd SPRES(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, CURR+32(%rsp)
    vmovsd CURL+32(%rsp), %xmm0
    vmaxsd SPRES(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, CURL+32(%rsp)

/* face c exists only for c >= 0 */
    test %rbx, %rbx
    js   .Lnextc

/* ================== 3. Riemann flux, face f = c ==================
 * L = right[f-1] (= PREVR), R = left[f] (= CURL) */
    vxorpd %xmm1, %xmm1, %xmm1
    vmovsd PREVR(%rsp), %xmm0            /* rho_L */
    vcomisd %xmm1, %xmm0
    jbe  .Lzc2
    vcomisd TINY(%rsp), %xmm0
    jb   .Lzflux
.Lzc2:
    vmovsd CURL(%rsp), %xmm0             /* rho_R */
    vcomisd %xmm1, %xmm0
    jbe  .Lzc3
    vcomisd TINY(%rsp), %xmm0
    jb   .Lzflux
.Lzc3:
    vmovsd PREVR+32(%rsp), %xmm0         /* p_L */
    vcomisd %xmm1, %xmm0
    jbe  .Lzc4
    vcomisd TINY(%rsp), %xmm0
    jb   .Lzflux
.Lzc4:
    vmovsd CURL+32(%rsp), %xmm0          /* p_R */
    vcomisd %xmm1, %xmm0
    jbe  .Lzok
    vcomisd TINY(%rsp), %xmm0
    jb   .Lzflux
.Lzok:
    vmovsd PREVR(%rsp), %xmm0            /* rhoL */
    vmovsd PREVR+8(%rsp), %xmm1          /* uL */
    vmovsd PREVR+16(%rsp), %xmm2         /* vL */
    vmovsd PREVR+24(%rsp), %xmm3         /* wL */
    vmovsd PREVR+32(%rsp), %xmm4         /* pL */
    vmovsd PREVR+40(%rsp), %xmm5         /* gL */
    vmovsd CURL(%rsp), %xmm6             /* rhoR */
    vmovsd CURL+8(%rsp), %xmm7           /* uR */
    vmovsd CURL+16(%rsp), %xmm8          /* vR */
    vmovsd CURL+24(%rsp), %xmm9          /* wR */
    vmovsd CURL+32(%rsp), %xmm10         /* pR */
    vmovsd CURL+40(%rsp), %xmm11         /* gR */
/* c_L, c_R */
    vmulsd %xmm4, %xmm5, %xmm12
    vdivsd %xmm0, %xmm12, %xmm12
    vsqrtsd %xmm12, %xmm12               /* cL */
    vmulsd %xmm10, %xmm11, %xmm13
    vdivsd %xmm6, %xmm13, %xmm13
    vsqrtsd %xmm13, %xmm13               /* cR */
/* SL, SR */
    vsubsd %xmm12, %xmm1, %xmm14
    vsubsd %xmm13, %xmm7, %xmm15
    vminsd %xmm15, %xmm14, %xmm14
    vmovsd %xmm14, SLV(%rsp)
    vaddsd %xmm12, %xmm1, %xmm14
    vaddsd %xmm13, %xmm7, %xmm15
    vmaxsd %xmm15, %xmm14, %xmm14
    vmovsd %xmm14, SRV(%rsp)
/* E_L */
    vmulsd %xmm1, %xmm1, %xmm13
    vmulsd %xmm2, %xmm2, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm3, %xmm3, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13        /* |v|^2 */
    vmulsd kc_half(%rip), %xmm0, %xmm14  /* 0.5*rho */
    vmulsd %xmm13, %xmm14, %xmm14
    vaddsd PREVR+48(%rsp), %xmm14, %xmm14
    vmovsd %xmm14, EL(%rsp)
/* E_R */
    vmulsd %xmm7, %xmm7, %xmm13
    vmulsd %xmm8, %xmm8, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vmulsd %xmm9, %xmm9, %xmm14
    vaddsd %xmm14, %xmm13, %xmm13
    vmulsd kc_half(%rip), %xmm6, %xmm14
    vmulsd %xmm13, %xmm14, %xmm14
    vaddsd CURL+48(%rsp), %xmm14, %xmm14
    vmovsd %xmm14, ER(%rsp)
/* U_L */
    vmovsd %xmm0, ULA(%rsp)
    vmulsd %xmm1, %xmm0, %xmm13
    vmovsd %xmm13, ULA+8(%rsp)
    vmulsd %xmm2, %xmm0, %xmm13
    vmovsd %xmm13, ULA+16(%rsp)
    vmulsd %xmm3, %xmm0, %xmm13
    vmovsd %xmm13, ULA+24(%rsp)
    vmovsd EL(%rsp), %xmm13
    vmovsd %xmm13, ULA+32(%rsp)
/* F_L */
    vmulsd %xmm1, %xmm0, %xmm13
    vmovsd %xmm13, FLA(%rsp)
    vmulsd %xmm1, %xmm13, %xmm14
    vaddsd %xmm4, %xmm14, %xmm14
    vmovsd %xmm14, FLA+8(%rsp)
    vmulsd %xmm2, %xmm13, %xmm14
    vmovsd %xmm14, FLA+16(%rsp)
    vmulsd %xmm3, %xmm13, %xmm14
    vmovsd %xmm14, FLA+24(%rsp)
    vmovsd EL(%rsp), %xmm14
    vaddsd %xmm4, %xmm14, %xmm14
    vmulsd %xmm1, %xmm14, %xmm14
    vmovsd %xmm14, FLA+32(%rsp)
/* U_R */
    vmovsd %xmm6, URA(%rsp)
    vmulsd %xmm7, %xmm6, %xmm13
    vmovsd %xmm13, URA+8(%rsp)
    vmulsd %xmm8, %xmm6, %xmm13
    vmovsd %xmm13, URA+16(%rsp)
    vmulsd %xmm9, %xmm6, %xmm13
    vmovsd %xmm13, URA+24(%rsp)
    vmovsd ER(%rsp), %xmm13
    vmovsd %xmm13, URA+32(%rsp)
/* F_R */
    vmulsd %xmm7, %xmm6, %xmm13
    vmovsd %xmm13, FRA(%rsp)
    vmulsd %xmm7, %xmm13, %xmm14
    vaddsd %xmm10, %xmm14, %xmm14
    vmovsd %xmm14, FRA+8(%rsp)
    vmulsd %xmm8, %xmm13, %xmm14
    vmovsd %xmm14, FRA+16(%rsp)
    vmulsd %xmm9, %xmm13, %xmm14
    vmovsd %xmm14, FRA+24(%rsp)
    vmovsd ER(%rsp), %xmm14
    vaddsd %xmm10, %xmm14, %xmm14
    vmulsd %xmm7, %xmm14, %xmm14
    vmovsd %xmm14, FRA+32(%rsp)

    test %r15, %r15
    jz   .Lnonhyb
    cmpq $0, (%r13,%rbx,8)               /* shock of cell c-1 */
    jne  .Lhll
    cmpq $0, 8(%r13,%rbx,8)              /* shock of cell c */
    jne  .Lhll
.Lnonhyb:
    vmovsd SLV(%rsp), %xmm14
    vxorpd %xmm15, %xmm15, %xmm15
    vcomisd %xmm15, %xmm14
    jae  .LuseFL                         /* SL >= 0 -> F_L */

/* --- HLLC star region --- */
    vmovsd SRV(%rsp), %xmm12
    vsubsd %xmm7, %xmm12, %xmm15         /* SR - uR */
    vmulsd %xmm6, %xmm7, %xmm13          /* rhoR*uR */
    vmulsd %xmm15, %xmm13, %xmm13        /* rhoR*uR*(SR-uR) */
    vmovsd SLV(%rsp), %xmm14
    vsubsd %xmm1, %xmm14, %xmm12         /* SL - uL */
    vmulsd %xmm0, %xmm1, %xmm5           /* rhoL*uL (xmm5 free) */
    vmulsd %xmm12, %xmm5, %xmm5          /* rhoL*uL*(SL-uL) */
    vsubsd %xmm5, %xmm13, %xmm13
    vaddsd %xmm4, %xmm13, %xmm13
    vsubsd %xmm10, %xmm13, %xmm13        /* qs numerator */
    vmulsd %xmm6, %xmm15, %xmm14         /* rhoR*(SR-uR) */
    vmulsd %xmm0, %xmm12, %xmm11         /* rhoL*(SL-uL) (xmm11 free) */
    vsubsd %xmm11, %xmm14, %xmm14        /* qs denominator */
    vdivsd %xmm14, %xmm13, %xmm15        /* qs */
    vmovsd %xmm15, QSV(%rsp)
    vsubsd %xmm1, %xmm15, %xmm12         /* qs - uL */
    vmulsd %xmm11, %xmm12, %xmm12
    vaddsd %xmm4, %xmm12, %xmm12         /* ps */
    vmovsd %xmm12, PSV(%rsp)

    vcomisd kc_zero(%rip), %xmm15
    jae  .LstarL                         /* qs >= 0 -> K=L, S=SL */
    vmovsd SRV(%rsp), %xmm12
    vcomisd kc_zero(%rip), %xmm12
    jae  .LstarR                         /* SR >= 0 -> K=R, S=SR */
/* else: F = F_R */
    vmovups FRA(%rsp), %xmm0
    vmovups %xmm0, FRES(%rsp)
    vmovups FRA+16(%rsp), %xmm0
    vmovups %xmm0, FRES+16(%rsp)
    vmovsd FRA+32(%rsp), %xmm0
    vmovsd %xmm0, FRES+32(%rsp)
    jmp  .Lvisc

.LstarL:
    vmovsd SLV(%rsp), %xmm6
    vmovsd %xmm6, SSTAT(%rsp)
    xor  %ecx, %ecx                      /* base offset for L */
    vmovsd EL(%rsp), %xmm5               /* E_K */
    jmp  .Lstcalc
.LstarR:
    vmovsd SRV(%rsp), %xmm11
    vmovsd %xmm11, SSTAT(%rsp)
    vmovsd %xmm6, %xmm0                  /* rhoK */
    vmovsd %xmm7, %xmm1                  /* uK */
    vmovsd %xmm8, %xmm2                  /* vK */
    vmovsd %xmm9, %xmm3                  /* wK */
    vmovsd %xmm10, %xmm4                 /* pK */
    vmovsd ER(%rsp), %xmm5               /* E_K */
    mov  $80, %ecx                       /* base offset for R */
/* fall through */
.Lstcalc:
    lea  FLA(%rsp), %rax
    add  %rcx, %rax                      /* F_K base */
    lea  ULA(%rsp), %r11
    add  %rcx, %r11                      /* U_K base */
    vmovsd SSTAT(%rsp), %xmm6            /* S */
    vsubsd QSV(%rsp), %xmm6, %xmm7       /* d = S - qs */
    vsubsd %xmm1, %xmm6, %xmm8           /* S - u */
    vmulsd %xmm0, %xmm8, %xmm9           /* rho*(S-u) */
    vdivsd %xmm7, %xmm9, %xmm9           /* Us0 */
    vmulsd %xmm8, %xmm5, %xmm10          /* E*(S-u) */
    vdivsd %xmm7, %xmm10, %xmm10
    vmulsd %xmm1, %xmm4, %xmm12          /* p*u */
    vmovsd PSV(%rsp), %xmm13
    vmulsd QSV(%rsp), %xmm13, %xmm13     /* ps*qs */
    vsubsd %xmm12, %xmm13, %xmm13
    vdivsd %xmm7, %xmm13, %xmm13
    vaddsd %xmm13, %xmm10, %xmm10        /* Us4 */
    vsubsd (%r11), %xmm9, %xmm13
    vmulsd %xmm6, %xmm13, %xmm13
    vaddsd (%rax), %xmm13, %xmm13
    vmovsd %xmm13, FRES(%rsp)            /* F0 */
    vmulsd QSV(%rsp), %xmm9, %xmm13      /* Us0*qs */
    vsubsd 8(%r11), %xmm13, %xmm13
    vmulsd %xmm6, %xmm13, %xmm13
    vaddsd 8(%rax), %xmm13, %xmm13
    vmovsd %xmm13, FRES+8(%rsp)          /* F1 */
    vmulsd %xmm2, %xmm9, %xmm13          /* Us0*v */
    vsubsd 16(%r11), %xmm13, %xmm13
    vmulsd %xmm6, %xmm13, %xmm13
    vaddsd 16(%rax), %xmm13, %xmm13
    vmovsd %xmm13, FRES+16(%rsp)         /* F2 */
    vmulsd %xmm3, %xmm9, %xmm13          /* Us0*w */
    vsubsd 24(%r11), %xmm13, %xmm13
    vmulsd %xmm6, %xmm13, %xmm13
    vaddsd 24(%rax), %xmm13, %xmm13
    vmovsd %xmm13, FRES+24(%rsp)         /* F3 */
    vsubsd 32(%r11), %xmm10, %xmm13
    vmulsd %xmm6, %xmm13, %xmm13
    vaddsd 32(%rax), %xmm13, %xmm13
    vmovsd %xmm13, FRES+32(%rsp)         /* F4 */
    jmp  .Lvisc

.LuseFL:
    vmovups FLA(%rsp), %xmm0
    vmovups %xmm0, FRES(%rsp)
    vmovups FLA+16(%rsp), %xmm0
    vmovups %xmm0, FRES+16(%rsp)
    vmovsd FLA+32(%rsp), %xmm0
    vmovsd %xmm0, FRES+32(%rsp)
    jmp  .Lvisc
.LuseFR:
    vmovups FRA(%rsp), %xmm0
    vmovups %xmm0, FRES(%rsp)
    vmovups FRA+16(%rsp), %xmm0
    vmovups %xmm0, FRES+16(%rsp)
    vmovsd FRA+32(%rsp), %xmm0
    vmovsd %xmm0, FRES+32(%rsp)
    jmp  .Lvisc

.Lhll:
    vmovsd SLV(%rsp), %xmm0
    vxorpd %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    ja   .LuseFL                         /* SL > 0 */
    vmovsd SRV(%rsp), %xmm0
    vcomisd %xmm1, %xmm0
    jb   .LuseFR                         /* SR < 0 */
    vmovsd SLV(%rsp), %xmm0
    vmovsd SRV(%rsp), %xmm1
    vmulsd %xmm0, %xmm1, %xmm4           /* SR*SL */
    vsubsd %xmm0, %xmm1, %xmm5           /* SR - SL */
    xor  %ecx, %ecx
.LhllL:
    vmovsd FLA(%rsp,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2           /* SR*F_L */
    vmovsd FRA(%rsp,%rcx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3           /* SL*F_R */
    vsubsd %xmm3, %xmm2, %xmm2
    vmovsd URA(%rsp,%rcx,8), %xmm3
    vsubsd ULA(%rsp,%rcx,8), %xmm3, %xmm3
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vdivsd %xmm5, %xmm2, %xmm2
    vmovsd %xmm2, FRES(%rsp,%rcx,8)
    inc  %rcx
    cmp  $5, %rcx
    jl   .LhllL
    jmp  .Lvisc

/* zero flux */
.Lzflux:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovups %xmm0, FRES(%rsp)
    vmovups %xmm0, FRES+16(%rsp)
    vmovsd %xmm0, FRES+32(%rsp)
    /* fall through */

/* ================== 4. artificial viscosity ================== */
.Lvisc:
    vmovsd -48(%rsi), %xmm0              /* uA */
    vsubsd 8(%rsi), %xmm0, %xmm0         /* uA - uB */
    vmaxsd kc_zero(%rip), %xmm0, %xmm0
    vmulsd CVISC(%rsp), %xmm0, %xmm0     /* nu */
    imul $40, %rbx, %rax
    add  %r14, %rax                      /* flux face pointer */
    vmovsd -56(%rsi), %xmm1              /* rhoA */
    vmovsd (%rsi), %xmm2                 /* rhoB */
    vmovsd -48(%rsi), %xmm3              /* uA */
    vmovsd 8(%rsi), %xmm4                /* uB */
    vmovsd -40(%rsi), %xmm5              /* vA */
    vmovsd 16(%rsi), %xmm6               /* vB */
    vmovsd -32(%rsi), %xmm7              /* wA */
    vmovsd 24(%rsi), %xmm8               /* wB */
    vmovsd -8(%rsi), %xmm9               /* reA */
    vmovsd 48(%rsi), %xmm10              /* reB */
    vsubsd %xmm2, %xmm1, %xmm11
    vmulsd %xmm0, %xmm11, %xmm11
    vaddsd FRES(%rsp), %xmm11, %xmm11
    vmovsd %xmm11, (%rax)
    vmulsd %xmm3, %xmm1, %xmm11
    vmulsd %xmm4, %xmm2, %xmm12
    vsubsd %xmm12, %xmm11, %xmm11
    vmulsd %xmm0, %xmm11, %xmm11
    vaddsd FRES+8(%rsp), %xmm11, %xmm11
    vmovsd %xmm11, 8(%rax)
    vmulsd %xmm5, %xmm1, %xmm11
    vmulsd %xmm6, %xmm2, %xmm12
    vsubsd %xmm12, %xmm11, %xmm11
    vmulsd %xmm0, %xmm11, %xmm11
    vaddsd FRES+16(%rsp), %xmm11, %xmm11
    vmovsd %xmm11, 16(%rax)
    vmulsd %xmm7, %xmm1, %xmm11
    vmulsd %xmm8, %xmm2, %xmm12
    vsubsd %xmm12, %xmm11, %xmm11
    vmulsd %xmm0, %xmm11, %xmm11
    vaddsd FRES+24(%rsp), %xmm11, %xmm11
    vmovsd %xmm11, 24(%rax)
    vmulsd %xmm3, %xmm3, %xmm11
    vmulsd %xmm5, %xmm5, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmulsd %xmm7, %xmm7, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmulsd kc_half(%rip), %xmm1, %xmm12  /* rhoA*0.5 */
    vmulsd %xmm11, %xmm12, %xmm12
    vaddsd %xmm9, %xmm12, %xmm12         /* CA energy */
    vmulsd %xmm4, %xmm4, %xmm11
    vmulsd %xmm6, %xmm6, %xmm13
    vaddsd %xmm13, %xmm11, %xmm11
    vmulsd %xmm8, %xmm8, %xmm13
    vaddsd %xmm13, %xmm11, %xmm11
    vmulsd kc_half(%rip), %xmm2, %xmm13  /* rhoB*0.5 */
    vmulsd %xmm11, %xmm13, %xmm13
    vaddsd %xmm10, %xmm13, %xmm13        /* CB energy */
    vsubsd %xmm13, %xmm12, %xmm12
    vmulsd %xmm0, %xmm12, %xmm12
    vaddsd FRES+32(%rsp), %xmm12, %xmm12
    vmovsd %xmm12, 32(%rax)

/* ---------- end of cell: right[] becomes previous, advance ---------- */
.Lnextc:
    vmovups CURR(%rsp), %xmm0
    vmovups %xmm0, PREVR(%rsp)
    vmovups CURR+16(%rsp), %xmm0
    vmovups %xmm0, PREVR+16(%rsp)
    vmovups CURR+32(%rsp), %xmm0
    vmovups %xmm0, PREVR+32(%rsp)
    vmovsd CURR+48(%rsp), %xmm0
    vmovsd %xmm0, PREVR+48(%rsp)
    add  $56, %rsi
    inc  %rbx
    cmp  %rbp, %rbx
    jle  .Lcell

    add  $496, %rsp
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
kc_abs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
kc_one:   .double 1.0
kc_zero:  .double 0.0
kc_two:   .double 2.0
kc_fiv:   .double 5.0
kc_sev:   .double 7.0
kc_elev:  .double 11.0
kc_13:    .double 13.0
kc_12:    .double 12.0
kc_025:   .double 0.25
kc_half:  .double 0.5
kc_six:   .double 6.0
kc_tent:  .double 0.1
kc_thr:   .double 0.3
kc_sxt:   .double 0.6
kc_e99:   .double 1e-99
kc_e36:   .double 1e-36
kc_e85:   .double 0.85
kc_e75:   .double 0.75

    .section .note.GNU-stack,"",@progbits
