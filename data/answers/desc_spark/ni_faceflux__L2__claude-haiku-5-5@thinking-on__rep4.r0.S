/*
 * ni_faceflux - x86-64 SysV, GNU as (AT&T syntax), SSE2 scalar code.
 * Signature:
 *   void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                    double tiny, double smalldens, double smallpres,
 *                    double cvisc, double *flux);
 *
 * Structure: for each cell C = -1..n, compute flattening f_C and the WENO-Z
 * style reconstructions Q+_C, Q-_C. For C >= 0, process face C using
 * Q+_{C-1} (kept from the previous iteration) and Q-_C.
 */

    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

    /* ---- stack frame offsets ---- */
    .equ OFF_TINY,    0
    .equ OFF_RHOMIN,  8
    .equ OFF_PMIN,   16
    .equ OFF_CV,     24
    .equ OFF_F,      32
    .equ OFF_HF,     40
    .equ OFF_NU,     48
    .equ OFF_CL,     56
    .equ OFF_CR,     64
    .equ OFF_EL,     72
    .equ OFF_ER,     80
    .equ OFF_SL,     88
    .equ OFF_SR,     96
    .equ OFF_QS,    104
    .equ OFF_PS,    112
    .equ OFF_H,     120      /* 3 doubles: 120,128,136 */
    .equ OFF_PREV,  144      /* 7 doubles */
    .equ OFF_CURP,  200      /* 7 doubles */
    .equ OFF_CURM,  256      /* 7 doubles */
    .equ OFF_RL,    312      /* 7 doubles */
    .equ OFF_RR,    368      /* 7 doubles */
    .equ OFF_FL,    424      /* 5 doubles */
    .equ OFF_FR,    464      /* 5 doubles */
    .equ OFF_UL,    504      /* 5 doubles */
    .equ OFF_UR,    544      /* 5 doubles */
    .equ OFF_USL,   584      /* 5 doubles */
    .equ OFF_USR,   624      /* 5 doubles */
    .equ OFF_FX,    664      /* 5 doubles */
    .equ OFF_WA,    704      /* 5 doubles */
    .equ OFF_WB,    744      /* 5 doubles */
    .equ FRAME,     784

    /* ---- macros ---- */

    /* if (0 < x < tiny) jump to .Lzero, x = off(%rsp) */
    .macro SMALLCHK off
    movsd \off(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe 9f
    ucomisd OFF_TINY(%rsp), %xmm0
    jb .Lzero
9:
    .endm

    /* sound speed and total energy for one floored side */
    .macro SIDE b, oc, oe
    movsd \b+8(%rsp), %xmm0          /* u */
    mulsd %xmm0, %xmm0
    movsd \b+16(%rsp), %xmm1         /* v */
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd \b+24(%rsp), %xmm1         /* w */
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0               /* |u|^2 */
    movsd \b(%rsp), %xmm2            /* rho */
    mulsd %xmm0, %xmm2
    mulsd C_HALF(%rip), %xmm2
    addsd \b+48(%rsp), %xmm2         /* E = 0.5 rho |u|^2 + eps */
    movsd %xmm2, \oe(%rsp)
    movsd \b+40(%rsp), %xmm3         /* gamma */
    mulsd \b+32(%rsp), %xmm3         /* gamma p */
    divsd \b(%rsp), %xmm3            /* a^2 */
    sqrtsd %xmm3, %xmm3
    movsd %xmm3, \oc(%rsp)           /* c */
    .endm

    /* fluxes F_s and conserved state U_s */
    .macro FLUXSIDE b, e, fo, uo
    movsd \b(%rsp), %xmm0
    mulsd \b+8(%rsp), %xmm0          /* ru = rho u */
    movsd %xmm0, \fo(%rsp)           /* F0 = rho u */
    movsd %xmm0, \uo+8(%rsp)         /* U1 = rho u */
    movsd %xmm0, %xmm1
    mulsd \b+8(%rsp), %xmm1          /* rho u u */
    addsd \b+32(%rsp), %xmm1         /* + p */
    movsd %xmm1, \fo+8(%rsp)         /* F1 */
    movsd %xmm0, %xmm1
    mulsd \b+16(%rsp), %xmm1         /* rho u v */
    movsd %xmm1, \fo+16(%rsp)        /* F2 */
    movsd %xmm0, %xmm1
    mulsd \b+24(%rsp), %xmm1         /* rho u w */
    movsd %xmm1, \fo+24(%rsp)        /* F3 */
    movsd \e(%rsp), %xmm1
    addsd \b+32(%rsp), %xmm1         /* E + p */
    mulsd \b+8(%rsp), %xmm1          /* (E+p) u */
    movsd %xmm1, \fo+32(%rsp)        /* F4 */
    movsd \b(%rsp), %xmm1
    movsd %xmm1, \uo(%rsp)           /* U0 = rho */
    movsd \b(%rsp), %xmm1
    mulsd \b+16(%rsp), %xmm1         /* rho v */
    movsd %xmm1, \uo+16(%rsp)        /* U2 */
    movsd \b(%rsp), %xmm1
    mulsd \b+24(%rsp), %xmm1         /* rho w */
    movsd %xmm1, \uo+24(%rsp)        /* U3 */
    movsd \e(%rsp), %xmm1
    movsd %xmm1, \uo+32(%rsp)        /* U4 = E */
    .endm

    /* star state U*_s */
    .macro USTAR b, e, s, uo
    movsd \s(%rsp), %xmm0
    subsd OFF_QS(%rsp), %xmm0        /* D = S - q* */
    movsd \s(%rsp), %xmm1
    subsd \b+8(%rsp), %xmm1          /* N = S - u */
    movsd \b(%rsp), %xmm2
    mulsd %xmm1, %xmm2
    divsd %xmm0, %xmm2               /* r = rho N / D */
    movsd %xmm2, \uo(%rsp)           /* r */
    movsd %xmm2, %xmm3
    mulsd OFF_QS(%rsp), %xmm3
    movsd %xmm3, \uo+8(%rsp)         /* r q* */
    movsd %xmm2, %xmm3
    mulsd \b+16(%rsp), %xmm3
    movsd %xmm3, \uo+16(%rsp)        /* r v */
    movsd %xmm2, %xmm3
    mulsd \b+24(%rsp), %xmm3
    movsd %xmm3, \uo+24(%rsp)        /* r w */
    movsd \e(%rsp), %xmm3
    mulsd %xmm1, %xmm3               /* E N */
    movsd OFF_PS(%rsp), %xmm4
    mulsd OFF_QS(%rsp), %xmm4        /* p* q* */
    addsd %xmm4, %xmm3
    movsd \b+32(%rsp), %xmm4
    mulsd \b+8(%rsp), %xmm4          /* p u */
    subsd %xmm4, %xmm3
    divsd %xmm0, %xmm3               /* (E N + p* q* - p u) / D */
    movsd %xmm3, \uo+32(%rsp)
    .endm

    /* W = (rho, rho u, rho v, rho w, E^v) for cell at pointer p */
    .macro WVEC p, o
    movsd 0(\p), %xmm0               /* rho */
    movsd %xmm0, \o(%rsp)
    movsd 8(\p), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, \o+8(%rsp)
    movsd 16(\p), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, \o+16(%rsp)
    movsd 24(\p), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, \o+24(%rsp)
    movsd 8(\p), %xmm4
    mulsd %xmm4, %xmm4
    movsd 16(\p), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4
    movsd 24(\p), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm4              /* |u|^2 */
    mulsd %xmm0, %xmm4
    mulsd C_HALF(%rip), %xmm4
    addsd 48(\p), %xmm4             /* E^v */
    movsd %xmm4, \o+32(%rsp)
    .endm

    /* ---- entry ---- */
ni_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $FRAME, %rsp

    movq %rdi, %r12                  /* n */
    movq %rsi, %r13                  /* q */
    movq %rdx, %r14                  /* shock */
    movq %rcx, %rbp                  /* hybrid */
    movq %r8, %r15                   /* flux */
    movsd %xmm0, OFF_TINY(%rsp)
    movsd %xmm1, OFF_RHOMIN(%rsp)
    movsd %xmm2, OFF_PMIN(%rsp)
    movsd %xmm3, OFF_CV(%rsp)
    movq $-1, %rbx                   /* C = -1 */

.Lloop:
    /* r11 = pointer to cell C-2 (q row for C-2) */
    leaq 1(%rbx), %r11
    imulq $56, %r11, %r11
    addq %r13, %r11

    /* ---- flattening f_C ---- */
    movsd 200(%r11), %xmm0           /* p_{C+1} */
    subsd 88(%r11), %xmm0            /* - p_{C-1} */
    andpd ABSM(%rip), %xmm0          /* Delta p */
    movsd 256(%r11), %xmm1           /* p_{C+2} */
    subsd 32(%r11), %xmm1            /* - p_{C-2} */
    andpd ABSM(%rip), %xmm1
    maxsd C_EPS99(%rip), %xmm1       /* max(eta, |...|) */
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2               /* b */
    movsd 152(%r11), %xmm3          /* gamma_C */
    mulsd 144(%r11), %xmm3           /* gamma_C p_C */
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4               /* Z */
    movsd C_085(%rip), %xmm5
    subsd %xmm2, %xmm5               /* 0.85 - b */
    divsd C_01(%rip), %xmm5          /* / (0.85-0.75) */
    minsd C_1(%rip), %xmm5
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5               /* a */
    movsd C_075(%rip), %xmm7
    subsd %xmm4, %xmm7               /* 0.75 - Z */
    divsd C_HALF(%rip), %xmm7        /* / (0.75-0.25) */
    minsd C_1(%rip), %xmm7
    maxsd %xmm5, %xmm7               /* candidate f */
    movsd 120(%r11), %xmm8           /* u_C */
    ucomisd 176(%r11), %xmm8         /* compare u_C with u_{C+1} */
    jbe .Lf_one                      /* not (u_{C+1} < u_C) -> f = 1 */
    movsd %xmm7, OFF_F(%rsp)
    jmp .Lf_done
.Lf_one:
    movsd C_1(%rip), %xmm7
    movsd %xmm7, OFF_F(%rsp)
.Lf_done:

    /* ---- reconstruction for cell C, all 7 variables ---- */
    xorl %r10d, %r10d
.Lrecon:
    movsd (%r11,%r10), %xmm0         /* qa = q_{-2} */
    movsd 56(%r11,%r10), %xmm1       /* qb = q_{-1} */
    movsd 112(%r11,%r10), %xmm2      /* qc = q_0 */
    movsd 168(%r11,%r10), %xmm3      /* qd = q_1 */
    movsd 224(%r11,%r10), %xmm4      /* qe = q_2 */

    /* beta1 -> xmm9 */
    movsd %xmm1, %xmm5
    mulsd C_2(%rip), %xmm5           /* 2qb */
    movsd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm2, %xmm6               /* t1 = qa-2qb+qc */
    movsd %xmm1, %xmm5
    mulsd C_4(%rip), %xmm5           /* 4qb */
    movsd %xmm0, %xmm8
    subsd %xmm5, %xmm8
    movsd %xmm2, %xmm7
    mulsd C_3(%rip), %xmm7           /* 3qc */
    addsd %xmm7, %xmm8               /* s1 = qa-4qb+3qc */
    mulsd %xmm6, %xmm6
    mulsd C_13_12(%rip), %xmm6
    mulsd %xmm8, %xmm8
    mulsd C_1_4(%rip), %xmm8
    movsd %xmm6, %xmm9
    addsd %xmm8, %xmm9

    /* beta2 -> xmm10 */
    movsd %xmm2, %xmm5
    mulsd C_2(%rip), %xmm5           /* 2qc */
    movsd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm3, %xmm6               /* t2 = qb-2qc+qd */
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7               /* s2 = qb-qd */
    mulsd %xmm6, %xmm6
    mulsd C_13_12(%rip), %xmm6
    mulsd %xmm7, %xmm7
    mulsd C_1_4(%rip), %xmm7
    movsd %xmm6, %xmm10
    addsd %xmm7, %xmm10

    /* beta3 -> xmm11 */
    movsd %xmm3, %xmm5
    mulsd C_2(%rip), %xmm5           /* 2qd */
    movsd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm4, %xmm6               /* t3 = qc-2qd+qe */
    movsd %xmm2, %xmm7
    mulsd C_3(%rip), %xmm7           /* 3qc */
    movsd %xmm3, %xmm5
    mulsd C_4(%rip), %xmm5           /* 4qd */
    subsd %xmm5, %xmm7
    addsd %xmm4, %xmm7               /* s3 = 3qc-4qd+qe */
    mulsd %xmm6, %xmm6
    mulsd C_13_12(%rip), %xmm6
    mulsd %xmm7, %xmm7
    mulsd C_1_4(%rip), %xmm7
    movsd %xmm6, %xmm11
    addsd %xmm7, %xmm11

    /* tau5 = |beta1 - beta3| -> xmm12 */
    movsd %xmm9, %xmm12
    subsd %xmm11, %xmm12
    andpd ABSM(%rip), %xmm12

    /* H_k = 1 + tau5/(beta_k + 1e-36) stored at OFF_H */
    movsd %xmm9, %xmm13
    addsd C_EPS36(%rip), %xmm13
    movsd %xmm12, %xmm14
    divsd %xmm13, %xmm14
    addsd C_1(%rip), %xmm14
    movsd %xmm14, OFF_H(%rsp)

    movsd %xmm10, %xmm13
    addsd C_EPS36(%rip), %xmm13
    movsd %xmm12, %xmm14
    divsd %xmm13, %xmm14
    addsd C_1(%rip), %xmm14
    movsd %xmm14, OFF_H+8(%rsp)

    movsd %xmm11, %xmm13
    addsd C_EPS36(%rip), %xmm13
    movsd %xmm12, %xmm14
    divsd %xmm13, %xmm14
    addsd C_1(%rip), %xmm14
    movsd %xmm14, OFF_H+16(%rsp)

    /* plus side: weights 0.1*H1, 0.6*H2, 0.3*H3 ; den -> xmm12 */
    movsd OFF_H(%rsp), %xmm13
    mulsd C_GP1(%rip), %xmm13
    movsd OFF_H+8(%rsp), %xmm14
    mulsd C_GP2(%rip), %xmm14
    movsd OFF_H+16(%rsp), %xmm15
    mulsd C_GP3(%rip), %xmm15
    movsd %xmm13, %xmm12
    addsd %xmm14, %xmm12
    addsd %xmm15, %xmm12

    /* numerator sum alpha*P -> xmm10 */
    /* P1 = qa/3 - 7qb/6 + 11qc/6 */
    movsd %xmm0, %xmm5
    mulsd C_1_3(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd C_7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd C_11_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm13, %xmm5
    movsd %xmm5, %xmm10
    /* P2 = -qb/6 + 5qc/6 + qd/3 */
    movsd %xmm2, %xmm5
    mulsd C_5_6(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd C_1_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd C_1_3(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm14, %xmm5
    addsd %xmm5, %xmm10
    /* P3 = qc/3 + 5qd/6 - qe/6 */
    movsd %xmm2, %xmm5
    mulsd C_1_3(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd C_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd C_1_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm15, %xmm5
    addsd %xmm5, %xmm10
    divsd %xmm12, %xmm10             /* SP */

    /* minus side: weights 0.3*H1, 0.6*H2, 0.1*H3 ; den -> xmm9 */
    movsd OFF_H(%rsp), %xmm13
    mulsd C_GM1(%rip), %xmm13
    movsd OFF_H+8(%rsp), %xmm14
    mulsd C_GM2(%rip), %xmm14
    movsd OFF_H+16(%rsp), %xmm15
    mulsd C_GM3(%rip), %xmm15
    movsd %xmm13, %xmm9
    addsd %xmm14, %xmm9
    addsd %xmm15, %xmm9

    /* numerator sum alpha*M -> xmm11 */
    /* M1 = -qa/6 + 5qb/6 + qc/3 */
    movsd %xmm1, %xmm5
    mulsd C_5_6(%rip), %xmm5
    movsd %xmm0, %xmm6
    mulsd C_1_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm2, %xmm6
    mulsd C_1_3(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm13, %xmm5
    movsd %xmm5, %xmm11
    /* M2 = qb/3 + 5qc/6 - qd/6 */
    movsd %xmm1, %xmm5
    mulsd C_1_3(%rip), %xmm5
    movsd %xmm2, %xmm6
    mulsd C_5_6(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm3, %xmm6
    mulsd C_1_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    mulsd %xmm14, %xmm5
    addsd %xmm5, %xmm11
    /* M3 = 11qc/6 - 7qd/6 + qe/3 */
    movsd %xmm2, %xmm5
    mulsd C_11_6(%rip), %xmm5
    movsd %xmm3, %xmm6
    mulsd C_7_6(%rip), %xmm6
    subsd %xmm6, %xmm5
    movsd %xmm4, %xmm6
    mulsd C_1_3(%rip), %xmm6
    addsd %xmm6, %xmm5
    mulsd %xmm15, %xmm5
    addsd %xmm5, %xmm11
    divsd %xmm9, %xmm11              /* SM */

    /* q+ = f SP + (1-f) qc ; q- = f SM + (1-f) qc */
    movsd OFF_F(%rsp), %xmm5         /* f */
    movsd C_1(%rip), %xmm6
    subsd %xmm5, %xmm6               /* 1-f */
    mulsd %xmm2, %xmm6               /* (1-f) qc */
    mulsd %xmm5, %xmm10
    addsd %xmm6, %xmm10              /* q+ */
    mulsd %xmm5, %xmm11
    addsd %xmm6, %xmm11              /* q- */

    /* if (q+ - qc)(qc - q-) <= 0 then both = qc */
    movsd %xmm10, %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm11, %xmm6
    mulsd %xmm6, %xmm5
    xorpd %xmm6, %xmm6
    ucomisd %xmm6, %xmm5
    ja .Lnoclip
    movsd %xmm2, %xmm10
    movsd %xmm2, %xmm11
.Lnoclip:
    movsd %xmm10, OFF_CURP(%rsp,%r10)
    movsd %xmm11, OFF_CURM(%rsp,%r10)
    addq $8, %r10
    cmpq $56, %r10
    jb .Lrecon

    /* ---- face processing for face C (only C >= 0) ---- */
    cmpq $0, %rbx
    jl .Lnext

    /* copy prev (Q+_{C-1}) -> RL, curM (Q-_C) -> RR */
    xorl %r10d, %r10d
.Lcopy:
    movsd OFF_PREV(%rsp,%r10), %xmm0
    movsd %xmm0, OFF_RL(%rsp,%r10)
    movsd OFF_CURM(%rsp,%r10), %xmm1
    movsd %xmm1, OFF_RR(%rsp,%r10)
    addq $8, %r10
    cmpq $56, %r10
    jb .Lcopy

    /* floors on density and pressure */
    movsd OFF_RL(%rsp), %xmm0
    maxsd OFF_RHOMIN(%rsp), %xmm0
    movsd %xmm0, OFF_RL(%rsp)
    movsd OFF_RL+32(%rsp), %xmm0
    maxsd OFF_PMIN(%rsp), %xmm0
    movsd %xmm0, OFF_RL+32(%rsp)
    movsd OFF_RR(%rsp), %xmm0
    maxsd OFF_RHOMIN(%rsp), %xmm0
    movsd %xmm0, OFF_RR(%rsp)
    movsd OFF_RR+32(%rsp), %xmm0
    maxsd OFF_PMIN(%rsp), %xmm0
    movsd %xmm0, OFF_RR+32(%rsp)

    /* H = shock[C] != 0 || shock[C+1] != 0 */
    movq $0, OFF_HF(%rsp)
    cmpq $0, (%r14,%rbx,8)
    jne .Lh1
    cmpq $0, 8(%r14,%rbx,8)
    je .Lh0
.Lh1:
    movq $1, OFF_HF(%rsp)
.Lh0:

    /* tiny checks -> zero Riemann flux */
    SMALLCHK OFF_RL
    SMALLCHK OFF_RL+32
    SMALLCHK OFF_RR
    SMALLCHK OFF_RR+32

    SIDE OFF_RL, OFF_CL, OFF_EL
    SIDE OFF_RR, OFF_CR, OFF_ER

    /* S_L and S_R */
    movsd OFF_RL+8(%rsp), %xmm0      /* uL */
    movsd OFF_CL(%rsp), %xmm1        /* cL */
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2               /* uL - cL */
    movsd OFF_RR+8(%rsp), %xmm3      /* uR */
    movsd OFF_CR(%rsp), %xmm4        /* cR */
    movsd %xmm3, %xmm5
    subsd %xmm4, %xmm5               /* uR - cR */
    minsd %xmm5, %xmm2
    movsd %xmm2, OFF_SL(%rsp)
    addsd %xmm1, %xmm0               /* uL + cL */
    addsd %xmm4, %xmm3               /* uR + cR */
    maxsd %xmm3, %xmm0
    movsd %xmm0, OFF_SR(%rsp)

    /* q* */
    movsd OFF_SR(%rsp), %xmm0
    subsd OFF_RR+8(%rsp), %xmm0      /* NR */
    movsd OFF_SL(%rsp), %xmm1
    subsd OFF_RL+8(%rsp), %xmm1      /* NL */
    movsd OFF_RR(%rsp), %xmm2
    mulsd %xmm0, %xmm2               /* rR NR */
    movsd OFF_RL(%rsp), %xmm3
    mulsd %xmm1, %xmm3               /* rL NL */
    movsd %xmm2, %xmm4
    subsd %xmm3, %xmm4               /* denominator */
    movsd %xmm2, %xmm5
    mulsd OFF_RR+8(%rsp), %xmm5      /* rR NR uR */
    movsd %xmm3, %xmm6
    mulsd OFF_RL+8(%rsp), %xmm6      /* rL NL uL */
    subsd %xmm6, %xmm5
    addsd OFF_RL+32(%rsp), %xmm5     /* + pL */
    subsd OFF_RR+32(%rsp), %xmm5     /* - pR */
    divsd %xmm4, %xmm5
    movsd %xmm5, OFF_QS(%rsp)

    /* p* = rL NL (q* - uL) + pL */
    movsd OFF_SL(%rsp), %xmm1
    subsd OFF_RL+8(%rsp), %xmm1      /* NL (recomputed) */
    movsd OFF_QS(%rsp), %xmm6
    subsd OFF_RL+8(%rsp), %xmm6      /* q* - uL */
    movsd OFF_RL(%rsp), %xmm7
    mulsd %xmm1, %xmm7               /* rL NL */
    mulsd %xmm6, %xmm7
    addsd OFF_RL+32(%rsp), %xmm7
    movsd %xmm7, OFF_PS(%rsp)

    /* fluxes and conserved states for both sides */
    FLUXSIDE OFF_RL, OFF_EL, OFF_FL, OFF_UL
    FLUXSIDE OFF_RR, OFF_ER, OFF_FR, OFF_UR

    /* star states */
    USTAR OFF_RL, OFF_EL, OFF_SL, OFF_USL
    USTAR OFF_RR, OFF_ER, OFF_SR, OFF_USR

    /* ---- choose Riemann flux mode ---- */
    cmpq $0, %rbp
    je .Lnohyb
    cmpq $0, OFF_HF(%rsp)
    je .Lnohyb
    /* hybrid */
    xorpd %xmm1, %xmm1
    movsd OFF_SL(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    ja .Lm_FL                        /* S_L > 0 */
    movsd OFF_SR(%rsp), %xmm2
    ucomisd %xmm1, %xmm2
    jb .Lm_FR                        /* S_L <= 0 and S_R < 0 */
    jmp .Lm_HLL
.Lnohyb:
    xorpd %xmm1, %xmm1
    movsd OFF_SL(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jae .Lm_FL                       /* S_L >= 0 */
    movsd OFF_QS(%rsp), %xmm2
    ucomisd %xmm1, %xmm2
    jae .Lm_Ls                       /* S_L < 0, q* >= 0 */
    movsd OFF_SR(%rsp), %xmm2
    ucomisd %xmm1, %xmm2
    jae .Lm_Rs                       /* S_L < 0, q* < 0, S_R >= 0 */
    jmp .Lm_FR

.Lm_FL:
    xorl %r10d, %r10d
.Lm_FL_l:
    movsd OFF_FL(%rsp,%r10), %xmm0
    movsd %xmm0, OFF_FX(%rsp,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lm_FL_l
    jmp .Lfinal

.Lm_FR:
    xorl %r10d, %r10d
.Lm_FR_l:
    movsd OFF_FR(%rsp,%r10), %xmm0
    movsd %xmm0, OFF_FX(%rsp,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lm_FR_l
    jmp .Lfinal

.Lm_Ls:
    xorl %r10d, %r10d
    movsd OFF_SL(%rsp), %xmm0
.Lm_Ls_l:
    movsd OFF_USL(%rsp,%r10), %xmm1
    subsd OFF_UL(%rsp,%r10), %xmm1
    mulsd %xmm0, %xmm1
    addsd OFF_FL(%rsp,%r10), %xmm1
    movsd %xmm1, OFF_FX(%rsp,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lm_Ls_l
    jmp .Lfinal

.Lm_Rs:
    xorl %r10d, %r10d
    movsd OFF_SR(%rsp), %xmm0
.Lm_Rs_l:
    movsd OFF_USR(%rsp,%r10), %xmm1
    subsd OFF_UR(%rsp,%r10), %xmm1
    mulsd %xmm0, %xmm1
    addsd OFF_FR(%rsp,%r10), %xmm1
    movsd %xmm1, OFF_FX(%rsp,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lm_Rs_l
    jmp .Lfinal

.Lm_HLL:
    movsd OFF_SR(%rsp), %xmm6
    mulsd OFF_SL(%rsp), %xmm6        /* SR*SL */
    movsd OFF_SR(%rsp), %xmm7
    subsd OFF_SL(%rsp), %xmm7        /* SR-SL */
    xorl %r10d, %r10d
.Lm_HLL_l:
    movsd OFF_SR(%rsp), %xmm0
    mulsd OFF_FL(%rsp,%r10), %xmm0   /* SR FL */
    movsd OFF_SL(%rsp), %xmm1
    mulsd OFF_FR(%rsp,%r10), %xmm1   /* SL FR */
    subsd %xmm1, %xmm0
    movsd OFF_UR(%rsp,%r10), %xmm2
    subsd OFF_UL(%rsp,%r10), %xmm2   /* UR - UL */
    mulsd %xmm6, %xmm2               /* SR SL (UR-UL) */
    addsd %xmm2, %xmm0
    divsd %xmm7, %xmm0
    movsd %xmm0, OFF_FX(%rsp,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lm_HLL_l
    jmp .Lfinal

.Lzero:
    xorpd %xmm0, %xmm0
    xorl %r10d, %r10d
.Lzero_l:
    movsd %xmm0, OFF_FX(%rsp,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lzero_l
    jmp .Lfinal

    /* ---- viscosity and final flux store ---- */
.Lfinal:
    leaq 2(%rbx), %rsi
    imulq $56, %rsi, %rsi
    addq %r13, %rsi                  /* cell A = C-1 */
    leaq 3(%rbx), %rdi
    imulq $56, %rdi, %rdi
    addq %r13, %rdi                  /* cell B = C */
    movsd 8(%rsi), %xmm0
    subsd 8(%rdi), %xmm0             /* uA - uB */
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd OFF_CV(%rsp), %xmm0
    movsd %xmm0, OFF_NU(%rsp)
    WVEC %rsi, OFF_WA
    WVEC %rdi, OFF_WB

    imulq $40, %rbx, %rdx
    addq %r15, %rdx                  /* &flux[5*C] */
    xorl %r10d, %r10d
.Lfl:
    movsd OFF_WA(%rsp,%r10), %xmm0
    subsd OFF_WB(%rsp,%r10), %xmm0
    mulsd OFF_NU(%rsp), %xmm0
    addsd OFF_FX(%rsp,%r10), %xmm0
    movsd %xmm0, (%rdx,%r10)
    addq $8, %r10
    cmpq $40, %r10
    jb .Lfl

    /* ---- prev <- curP and next cell ---- */
.Lnext:
    xorl %r10d, %r10d
.Lcp:
    movsd OFF_CURP(%rsp,%r10), %xmm0
    movsd %xmm0, OFF_PREV(%rsp,%r10)
    addq $8, %r10
    cmpq $56, %r10
    jb .Lcp

    incq %rbx
    cmpq %r12, %rbx
    jle .Lloop

    /* ---- epilogue ---- */
    addq $FRAME, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size ni_faceflux, .-ni_faceflux

    /* ---- constants ---- */
    .section .rodata
    .p2align 4
ABSM:    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
C_1:     .double 1.0
C_2:     .double 2.0
C_3:     .double 3.0
C_4:     .double 4.0
C_HALF:  .double 0.5
C_13_12: .double 1.0833333333333333
C_1_4:   .double 0.25
C_1_3:   .double 0.3333333333333333
C_1_6:   .double 0.16666666666666666
C_5_6:   .double 0.8333333333333334
C_7_6:   .double 1.1666666666666667
C_11_6:  .double 1.8333333333333333
C_EPS36: .double 1e-36
C_EPS99: .double 1e-99
C_085:   .double 0.85
C_075:   .double 0.75
C_01:    .double 0.1
C_GP1:   .double 0.1
C_GP2:   .double 0.6
C_GP3:   .double 0.3
C_GM1:   .double 0.3
C_GM2:   .double 0.6
C_GM3:   .double 0.1

    .section .note.GNU-stack,"",@progbits
