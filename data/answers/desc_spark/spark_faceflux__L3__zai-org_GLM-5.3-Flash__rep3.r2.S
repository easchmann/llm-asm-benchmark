/* spark_faceflux - x86-64, GNU assembler, AT&T syntax, System V ABI.
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * Integer args: n=rdi, q=rsi, shock=rdx, hybrid=rcx, flux=r8
 * Float args:   tiny=xmm0, smalldens=xmm1, smallpres=xmm2, cvisc=xmm3
 *
 * Each primitive cell holds 7 doubles in this order:
 *   0 rho, 1 u, 2 v, 3 w, 4 p, 5 gamma, 6 internal energy per volume
 * Cell i starts at q + 8*(7*(i+4)).
 */

    .text
    .globl spark_faceflux
    .type  spark_faceflux, @function

/* --------------- stack frame layout (rsp relative) --------------- */
    .set CSL0, 0       /* conserved L: rho        */
    .set CSL1, 8       /* conserved L: rho u      */
    .set CSL2, 16      /* conserved L: rho v      */
    .set CSL3, 24      /* conserved L: rho w      */
    .set CSL4, 32      /* conserved L: E          */
    .set CSR0, 40      /* conserved R: rho        */
    .set CSR1, 48      /* conserved R: rho u      */
    .set CSR2, 56      /* conserved R: rho v      */
    .set CSR3, 64      /* conserved R: rho w      */
    .set CSR4, 72      /* conserved R: E          */
    .set LS0, 80       /* face state L: rho       */
    .set LS1, 88       /* face state L: u         */
    .set LS2, 96       /* face state L: v         */
    .set LS3, 104      /* face state L: w         */
    .set LS4, 112      /* face state L: p         */
    .set LS5, 120      /* face state L: gamma     */
    .set LS6, 128      /* face state L: e         */
    .set RS0, 136      /* face state R: rho       */
    .set RS1, 144      /* face state R: u         */
    .set RS2, 152      /* face state R: v         */
    .set RS3, 160      /* face state R: w         */
    .set RS4, 168      /* face state R: p         */
    .set RS5, 176      /* face state R: gamma     */
    .set RS6, 184      /* face state R: e         */
    .set STAR0, 192    /* HLLC star rho           */
    .set STAR1, 200    /* HLLC star rho qs        */
    .set STAR2, 208    /* HLLC star rho v         */
    .set STAR3, 216    /* HLLC star rho w         */
    .set STAR4, 224    /* HLLC star E             */
    .set SSTV, 232     /* HLLC wave speed S       */
    .set SLV, 240      /* SL                      */
    .set SRV, 248      /* SR                      */
    .set SRSL, 256     /* SR*SL                   */
    .set INVSLR, 264   /* 1/(SR-SL)               */
    .set QSV, 272      /* qs                      */
    .set PSV, 280      /* ps                      */
    .set TINY, 288
    .set SDENS, 296
    .set SPRES, 304
    .set CVISC, 312
    .set COEFA, 320    /* flattening coef cell f-1 */
    .set COEFB, 328    /* flattening coef cell f   */
    .set FRAMESZ, 336

/* --------------- constants --------------- */
    .section .rodata
    .align 8
LC_one:
    .double 1.0
LC_zero:
    .double 0.0
LC_half:
    .double 0.5
LC_q4:
    .double 0.25
LC_p1:
    .double 0.1
LC_p3:
    .double 0.3
LC_p6:
    .double 0.6
LC_p85:
    .double 0.85
LC_p75:
    .double 0.75
LC_flatden:              /* (0.85 - 0.75) as computed in double */
    .double 0.09999999999999998
LC_1em99:
    .double 1e-99
LC_1ep36:
    .double 1e-36
LC_c1312:                /* 13/12 */
    .double 1.0833333333333333
LC_three:
    .double 3.0
LC_four:
    .double 4.0
LC_five:
    .double 5.0
LC_six:
    .double 6.0
LC_seven:
    .double 7.0
LC_eleven:
    .double 11.0
LC_absmask:
    .quad 0x7fffffffffffffff
    .text

/* --------------- macro: one j-term of the flattener --------------- */
/* in : rdi = base (var0) of the cell whose coefficient is computed       */
/*      off = byte offset of cell j (var0) relative to cell c            */
/*      xmm15 = |abs| mask, xmm0 = running minimum of the j values       */
.macro FLATJ off
    lea  \off(%rdi), %rsi
    movsd 88(%rsi), %xmm1            /* p(j+1) */
    subsd -24(%rsi), %xmm1           /* - p(j-1) */
    movsd %xmm1, %xmm3
    andpd %xmm15, %xmm3              /* d = |p(j+1)-p(j-1)| */
    movsd 144(%rsi), %xmm2           /* p(j+2) */
    subsd -80(%rsi), %xmm2           /* - p(j-2) */
    andpd %xmm15, %xmm2
    maxsd LC_1em99(%rip), %xmm2      /* denominator at least 1e-99 */
    movsd %xmm3, %xmm1
    divsd %xmm2, %xmm1               /* beta */
    movsd 40(%rsi), %xmm4            /* gamma_j */
    mulsd 32(%rsi), %xmm4            /* gamma_j * p_j */
    divsd %xmm4, %xmm3               /* z */
    movsd 64(%rsi), %xmm5            /* u(j+1) */
    comisd -48(%rsi), %xmm5          /* compare with u(j-1) */
    jae 90f
    movsd LC_p85(%rip), %xmm6
    subsd %xmm1, %xmm6               /* 0.85 - beta */
    divsd LC_flatden(%rip), %xmm6    /* /(0.85-0.75) */
    maxsd LC_zero(%rip), %xmm6       /* clamp low */
    minsd LC_one(%rip), %xmm6        /* clamp high */
    movsd LC_p75(%rip), %xmm7
    subsd %xmm3, %xmm7               /* 0.75 - z */
    divsd LC_half(%rip), %xmm7       /* /(0.75-0.25) */
    minsd LC_one(%rip), %xmm7        /* cap at 1 */
    maxsd %xmm7, %xmm6               /* value = larger of the two */
    jmp 91f
90:
    movsd LC_one(%rip), %xmm6
91:
    minsd %xmm6, %xmm0
.endm

/* --------------- macro: zero-flux trigger test --------------- */
/* If 0 < value < tiny, jump to the zero-flux path. */
.macro CHKZ m
    movsd \m, %xmm6
    comisd LC_zero(%rip), %xmm6
    jbe 7f                           /* value <= 0: no trigger */
    comisd TINY(%rsp), %xmm6
    jb .Lzeroflux                    /* 0 < value < tiny */
7:
.endm

/* --------------- macro: emit one flux component --------------- */
/* APPLY foff, ULc, URc, STARc
 * inputs: xmm0 = conserved U of left state
 *         xmm1 = conserved U of right state
 *         xmm2 = physical flux from left state
 *         xmm3 = physical flux from right state
 * r11d = mode: 0 left flux, 1 right flux, 2 HLL, 3/4 HLLC star
 * r9d  = star side: 0 left, 1 right
 * SSTV = wave speed S of the star state
 */
.macro APPLY foff, ULc, URc, STARc
    testl %r11d, %r11d
    jz 61\@                          /* mode 0: left flux */
    cmpl $1, %r11d
    je 62\@                          /* mode 1: right flux */
    cmpl $2, %r11d
    je 63\@                          /* mode 2: HLL */
    /* modes 3/4: HLLC, F_side + S*(Ustar - U_side) */
    movsd \STARc, %xmm6
    testl %r9d, %r9d
    je 64\@
    subsd \URc, %xmm6                /* Ustar - UR */
    movsd SSTV(%rsp), %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm3, %xmm7
    jmp 65\@
64\@:
    subsd \ULc, %xmm6                /* Ustar - UL */
    movsd SSTV(%rsp), %xmm7
    mulsd %xmm6, %xmm7
    addsd %xmm2, %xmm7
65\@:
    movsd %xmm7, \foff(%rbp)
    jmp 69\@
61\@:
    movsd %xmm2, \foff(%rbp)
    jmp 69\@
62\@:
    movsd %xmm3, \foff(%rbp)
    jmp 69\@
63\@:
    /* HLL: (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd SRV(%rsp), %xmm4
    mulsd %xmm2, %xmm4
    movsd SLV(%rsp), %xmm5
    mulsd %xmm3, %xmm5
    subsd %xmm5, %xmm4
    subsd %xmm0, %xmm1
    movsd SRSL(%rsp), %xmm5
    mulsd %xmm1, %xmm5
    addsd %xmm5, %xmm4
    mulsd INVSLR(%rsp), %xmm4
    movsd %xmm4, \foff(%rbp)
69\@:
.endm

/* --------------- flattening coefficient of one cell --------------- */
/* in : rdi = base (var0) of cell c, rax = return address
 * out: xmm0 = coefficient
 * clobbers rsi, xmm1-7, xmm15
 */
coef_calc:
    movsd LC_absmask(%rip), %xmm15
    movsd LC_one(%rip), %xmm0
    FLATJ -56                        /* j = c-1 */
    FLATJ 0                          /* j = c */
    FLATJ 56                         /* j = c+1 */
    jmp *%rax

/* --------------- WENO-Z reconstruction --------------- */
/* in : rsi = base of the stencil (s0 = var of cell c-2, next cells at +56)
 *      xmm0 = flattening coefficient of cell c
 *      rdx = variable index (for the density/pressure clamps)
 *      rax = return address
 * out: xmm0 = right-face value, xmm1 = left-face value
 * clobbers xmm1-15, rsi
 */
weno_reco:
    movsd (%rsi), %xmm1              /* s0 */
    movsd 56(%rsi), %xmm2            /* s1 */
    movsd 112(%rsi), %xmm3           /* s2 */
    movsd 168(%rsi), %xmm4           /* s3 */
    movsd 224(%rsi), %xmm5           /* s4 */

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd %xmm2, %xmm6
    addsd %xmm2, %xmm6               /* 2 s1 */
    movsd %xmm1, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm1, %xmm8
    subsd %xmm6, %xmm8
    subsd %xmm6, %xmm8               /* s0 - 4 s1 */
    movsd %xmm3, %xmm9
    mulsd LC_three(%rip), %xmm9      /* 3 s2 */
    addsd %xmm9, %xmm8
    mulsd %xmm8, %xmm8
    mulsd LC_c1312(%rip), %xmm7
    mulsd LC_q4(%rip), %xmm8
    movsd %xmm7, %xmm10
    addsd %xmm8, %xmm10              /* b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd %xmm3, %xmm6
    addsd %xmm3, %xmm6               /* 2 s2 */
    movsd %xmm2, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm2, %xmm8
    subsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd LC_c1312(%rip), %xmm7
    mulsd LC_q4(%rip), %xmm8
    movsd %xmm7, %xmm11
    addsd %xmm8, %xmm11              /* b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd %xmm4, %xmm6
    addsd %xmm4, %xmm6               /* 2 s3 */
    movsd %xmm3, %xmm7
    subsd %xmm6, %xmm7
    addsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    movsd %xmm3, %xmm8
    mulsd LC_three(%rip), %xmm8      /* 3 s2 */
    movsd %xmm4, %xmm9
    mulsd LC_four(%rip), %xmm9       /* 4 s3 */
    subsd %xmm9, %xmm8
    addsd %xmm5, %xmm8
    mulsd %xmm8, %xmm8
    mulsd LC_c1312(%rip), %xmm7
    mulsd LC_q4(%rip), %xmm8
    movsd %xmm7, %xmm12
    addsd %xmm8, %xmm12              /* b3 */

    /* tau = |b1 - b3| */
    movsd LC_absmask(%rip), %xmm9
    movsd %xmm10, %xmm13
    subsd %xmm12, %xmm13
    andpd %xmm9, %xmm13              /* tau */

    /* c_k = 1 + tau/(b_k + 1e-36) */
    movsd %xmm10, %xmm6
    addsd LC_1ep36(%rip), %xmm6
    movsd %xmm13, %xmm14
    divsd %xmm6, %xmm14
    addsd LC_one(%rip), %xmm14       /* c1 */
    movsd %xmm11, %xmm6
    addsd LC_1ep36(%rip), %xmm6
    movsd %xmm13, %xmm7
    divsd %xmm6, %xmm7
    addsd LC_one(%rip), %xmm7        /* c2 */
    movsd %xmm12, %xmm6
    addsd LC_1ep36(%rip), %xmm6
    divsd %xmm6, %xmm13
    addsd LC_one(%rip), %xmm13       /* c3 */
    /* xmm14 = c1, xmm7 = c2, xmm13 = c3 */

    /* right-face numerator/denominator */
    xorpd %xmm6, %xmm6               /* num_r */
    xorpd %xmm8, %xmm8               /* den_r */
    xorpd %xmm10, %xmm10             /* num_l */
    xorpd %xmm15, %xmm15             /* den_l */

    /* right sub-stencil A: (2s0-7s1+11s2)/6, weight 0.1*c1 */
    movsd %xmm1, %xmm12
    addsd %xmm1, %xmm12              /* 2 s0 */
    movsd %xmm2, %xmm14
    mulsd LC_seven(%rip), %xmm14
    subsd %xmm14, %xmm12
    movsd %xmm3, %xmm14
    mulsd LC_eleven(%rip), %xmm14
    addsd %xmm14, %xmm12
    divsd LC_six(%rip), %xmm12
    movsd %xmm7, %xmm14
    mulsd LC_p1(%rip), %xmm14
    addsd %xmm14, %xmm8
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm6

    /* right sub-stencil B: (-s1+5s2+2s3)/6, weight 0.6*c2 */
    movsd %xmm4, %xmm12
    addsd %xmm4, %xmm12              /* 2 s3 */
    movsd %xmm3, %xmm14
    mulsd LC_five(%rip), %xmm14      /* 5 s2 */
    addsd %xmm14, %xmm12
    subsd %xmm2, %xmm12              /* - s1 */
    divsd LC_six(%rip), %xmm12
    movsd %xmm13, %xmm14
    mulsd LC_p6(%rip), %xmm14
    addsd %xmm14, %xmm8
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm6

    /* right sub-stencil C: (2s2+5s3-s4)/6, weight 0.3*c3 */
    movsd %xmm3, %xmm12
    addsd %xmm3, %xmm12              /* 2 s2 */
    movsd %xmm4, %xmm14
    mulsd LC_five(%rip), %xmm14      /* 5 s3 */
    addsd %xmm14, %xmm12
    subsd %xmm5, %xmm12              /* - s4 */
    divsd LC_six(%rip), %xmm12
    movsd %xmm7, %xmm14
    mulsd LC_p3(%rip), %xmm14
    addsd %xmm14, %xmm8
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm6

    /* left sub-stencil A: (-s0+5s1+2s2)/6, weight 0.3*c1 */
    movsd %xmm3, %xmm12
    addsd %xmm3, %xmm12              /* 2 s2 */
    movsd %xmm2, %xmm14
    mulsd LC_five(%rip), %xmm14      /* 5 s1 */
    addsd %xmm14, %xmm12
    subsd %xmm1, %xmm12              /* - s0 */
    divsd LC_six(%rip), %xmm12
    movsd %xmm7, %xmm14
    mulsd LC_p3(%rip), %xmm14
    addsd %xmm14, %xmm15
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm10

    /* left sub-stencil B: (2s1+5s2-s3)/6, weight 0.6*c2 */
    movsd %xmm2, %xmm12
    addsd %xmm2, %xmm12              /* 2 s1 */
    movsd %xmm3, %xmm14
    mulsd LC_five(%rip), %xmm14      /* 5 s2 */
    addsd %xmm14, %xmm12
    subsd %xmm4, %xmm12              /* - s3 */
    divsd LC_six(%rip), %xmm12
    movsd %xmm13, %xmm14
    mulsd LC_p6(%rip), %xmm14
    addsd %xmm14, %xmm15
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm10

    /* left sub-stencil C: (11s2-7s3+2s4)/6, weight 0.1*c3 */
    movsd %xmm3, %xmm12
    mulsd LC_eleven(%rip), %xmm12    /* 11 s2 */
    movsd %xmm4, %xmm14
    mulsd LC_seven(%rip), %xmm14     /* 7 s3 */
    subsd %xmm14, %xmm12
    movsd %xmm5, %xmm14
    addsd %xmm5, %xmm14              /* 2 s4 */
    addsd %xmm14, %xmm12
    divsd LC_six(%rip), %xmm12
    movsd %xmm7, %xmm14
    mulsd LC_p1(%rip), %xmm14
    addsd %xmm14, %xmm15
    mulsd %xmm12, %xmm14
    addsd %xmm14, %xmm10

    /* normalise */
    divsd %xmm8, %xmm6               /* right raw */
    divsd %xmm15, %xmm10             /* left raw */

    /* mix with the cell value: coef*value + (1-coef)*s2 */
    movsd LC_one(%rip), %xmm8
    subsd %xmm0, %xmm8               /* 1 - coef */
    mulsd %xmm3, %xmm8               /* (1-coef)*s2 */
    movsd %xmm0, %xmm11
    mulsd %xmm6, %xmm11
    addsd %xmm8, %xmm11              /* right */
    movsd %xmm0, %xmm12
    mulsd %xmm10, %xmm12
    addsd %xmm8, %xmm12              /* left */

    /* if (right-s2)*(s2-left) <= 0 then both = s2 */
    movsd %xmm11, %xmm6
    subsd %xmm3, %xmm6               /* right - s2 */
    movsd %xmm3, %xmm7
    subsd %xmm12, %xmm7              /* s2 - left */
    mulsd %xmm7, %xmm6
    comisd LC_zero(%rip), %xmm6
    ja 1f
    movsd %xmm3, %xmm11
    movsd %xmm3, %xmm12
1:
    /* variable-dependent clamps */
    testq %rdx, %rdx
    jnz 2f
    maxsd SDENS(%rsp), %xmm11
    maxsd SDENS(%rsp), %xmm12
    jmp 3f
2:
    cmpq $4, %rdx
    jne 3f
    maxsd SPRES(%rsp), %xmm11
    maxsd SPRES(%rsp), %xmm12
3:
    movsd %xmm11, %xmm0              /* return right-face value */
    movsd %xmm12, %xmm1              /* return left-face value */
    jmp *%rax

/* --------------- main --------------- */
spark_faceflux:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $FRAMESZ, %rsp

    movq %rcx, %r15                  /* hybrid */
    movsd %xmm0, TINY(%rsp)
    movsd %xmm1, SDENS(%rsp)
    movsd %xmm2, SPRES(%rsp)
    movsd %xmm3, CVISC(%rsp)
    movq %rdi, %r13                  /* n */
    movq %rsi, %r12                  /* q */
    movq %rdx, %r14                  /* shock */
    movq %r8, %rbp                   /* flux */
    leaq 224(%r12), %rcx             /* base (var0) of cell f, f = 0 */
    xorl %ebx, %ebx                  /* f = 0 */

.Lface_loop:
    /* step 1: flattening coefficients of cells f-1 and f */
    leaq -56(%rcx), %rdi
    leaq .LcA(%rip), %rax
    jmp coef_calc
.LcA:
    movsd %xmm0, COEFA(%rsp)
    movq %rcx, %rdi
    leaq .LcB(%rip), %rax
    jmp coef_calc
.LcB:
    movsd %xmm0, COEFB(%rsp)

    /* step 2: WENO reconstruction of the 7 variables of both faces */
    xorl %r10d, %r10d
.Lvr:
    leaq -168(%rcx,%r10,8), %rsi     /* s0 = cell f-3, var r10 */
    movq %r10, %rdx
    movsd COEFA(%rsp), %xmm0
    leaq .LvrL(%rip), %rax
    jmp weno_reco
.LvrL:
    movsd %xmm0, LS0(%rsp,%r10,8)    /* left state = right-face of cell f-1 */
    leaq -112(%rcx,%r10,8), %rsi     /* s0 = cell f-2, var r10 */
    movq %r10, %rdx
    movsd COEFB(%rsp), %xmm0
    leaq .LvrR(%rip), %rax
    jmp weno_reco
.LvrR:
    movsd %xmm1, RS0(%rsp,%r10,8)    /* right state = left-face of cell f */
    incq %r10
    cmpq $7, %r10
    jl .Lvr

    /* conserved vectors of both face states */
    movsd LS0(%rsp), %xmm14          /* rho L */
    movsd %xmm14, CSL0(%rsp)
    movsd %xmm14, %xmm6
    mulsd LS1(%rsp), %xmm6
    movsd %xmm6, CSL1(%rsp)          /* rho uL */
    movsd %xmm14, %xmm6
    mulsd LS2(%rsp), %xmm6
    movsd %xmm6, CSL2(%rsp)
    movsd %xmm14, %xmm6
    mulsd LS3(%rsp), %xmm6
    movsd %xmm6, CSL3(%rsp)
    movsd LS1(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    movsd LS2(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    movsd LS3(%rsp), %xmm7
    mulsd %xmm7, %xmm7
    addsd %xmm7, %xmm6
    mulsd %xmm14, %xmm6
    mulsd LC_half(%rip), %xmm6
    addsd LS6(%rsp), %xmm6
    movsd %xmm6, CSL4(%rsp)          /* EL */
    movsd RS0(%rsp), %xmm15          /* rho R */
    movsd %xmm15, CSR0(%rsp)
    movsd %xmm15, %xmm8
    mulsd RS1(%rsp), %xmm8
    movsd %xmm8, CSR1(%rsp)
    movsd %xmm15, %xmm8
    mulsd RS2(%rsp), %xmm8
    movsd %xmm8, CSR2(%rsp)
    movsd %xmm15, %xmm8
    mulsd RS3(%rsp), %xmm8
    movsd %xmm8, CSR3(%rsp)
    movsd RS1(%rsp), %xmm8
    mulsd %xmm8, %xmm8
    movsd RS2(%rsp), %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movsd RS3(%rsp), %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm15, %xmm8
    mulsd LC_half(%rip), %xmm8
    addsd RS6(%rsp), %xmm8
    movsd %xmm8, CSR4(%rsp)          /* ER */

    /* sound speeds */
    movsd LS5(%rsp), %xmm14
    mulsd LS4(%rsp), %xmm14
    divsd LS0(%rsp), %xmm14
    sqrtsd %xmm14, %xmm14            /* cL */
    movsd RS5(%rsp), %xmm15
    mulsd RS4(%rsp), %xmm15
    divsd RS0(%rsp), %xmm15
    sqrtsd %xmm15, %xmm15            /* cR */
    /* Davis wave speeds */
    movsd LS1(%rsp), %xmm6
    subsd %xmm14, %xmm6              /* uL - cL */
    movsd RS1(%rsp), %xmm7
    subsd %xmm15, %xmm7              /* uR - cR */
    minsd %xmm7, %xmm6
    movsd %xmm6, SLV(%rsp)
    movsd LS1(%rsp), %xmm6
    addsd %xmm14, %xmm6              /* uL + cL */
    movsd RS1(%rsp), %xmm7
    addsd %xmm15, %xmm7              /* uR + cR */
    maxsd %xmm7, %xmm6
    movsd %xmm6, SRV(%rsp)
    movsd SRV(%rsp), %xmm6
    mulsd SLV(%rsp), %xmm6
    movsd %xmm6, SRSL(%rsp)          /* SR*SL */
    movsd SRV(%rsp), %xmm7
    subsd SLV(%rsp), %xmm7
    movsd LC_one(%rip), %xmm6
    divsd %xmm7, %xmm6
    movsd %xmm6, INVSLR(%rsp)        /* 1/(SR-SL) */

    /* zero-flux trigger test */
    CHKZ LS0(%rsp)                   /* rho L */
    CHKZ RS0(%rsp)                   /* rho R */
    CHKZ LS4(%rsp)                   /* p L */
    CHKZ RS4(%rsp)                   /* p R */

    /* mode selection */
    testq %r15, %r15
    jz .Lnshock
    movq (%r14,%rbx,8), %rax         /* shock flag of cell f-1 */
    orq 8(%r14,%rbx,8), %rax         /* shock flag of cell f */
    jz .Lnshock
    /* hybrid shock path */
    movsd SLV(%rsp), %xmm6
    comisd LC_zero(%rip), %xmm6
    ja .Lm0                          /* SL > 0: left flux */
    movsd SRV(%rsp), %xmm6
    comisd LC_zero(%rip), %xmm6
    jb .Lm1                          /* SR < 0: right flux */
    xorl %r9d, %r9d
    movl $2, %r11d                   /* HLL */
    jmp .Lriemann
.Lnshock:
    movsd SLV(%rsp), %xmm6
    comisd LC_zero(%rip), %xmm6
    jae .Lm0                         /* SL >= 0: left flux */
    /* contact speed qs and star pressure ps */
    movsd SRV(%rsp), %xmm1
    subsd RS1(%rsp), %xmm1           /* SR - uR */
    movsd RS0(%rsp), %xmm2
    mulsd %xmm1, %xmm2               /* rhoR*(SR-uR) */
    movsd %xmm2, %xmm3
    mulsd RS1(%rsp), %xmm3           /* rhoR*uR*(SR-uR) */
    movsd SLV(%rsp), %xmm4
    subsd LS1(%rsp), %xmm4           /* SL - uL */
    movsd LS0(%rsp), %xmm5
    mulsd %xmm4, %xmm5               /* rhoL*(SL-uL) */
    movsd %xmm5, %xmm6
    mulsd LS1(%rsp), %xmm6           /* rhoL*uL*(SL-uL) */
    subsd %xmm5, %xmm2               /* denominator */
    subsd %xmm6, %xmm3
    addsd LS4(%rsp), %xmm3           /* + pL */
    subsd RS4(%rsp), %xmm3           /* - pR */
    divsd %xmm2, %xmm3               /* qs */
    movsd %xmm3, QSV(%rsp)
    movsd QSV(%rsp), %xmm7
    subsd LS1(%rsp), %xmm7           /* qs - uL */
    mulsd %xmm7, %xmm5               /* rhoL*(SL-uL)*(qs-uL) */
    addsd LS4(%rsp), %xmm5
    movsd %xmm5, PSV(%rsp)           /* ps */
    comisd LC_zero(%rip), %xmm3
    jae .Lm3                         /* qs >= 0: left star state */
    movsd SRV(%rsp), %xmm6
    comisd LC_zero(%rip), %xmm6
    jae .Lm4                         /* qs < 0 and SR >= 0: right star */
    jmp .Lm1                         /* SR < 0: right flux */

.Lm0:
    xorl %r9d, %r9d
    movl $0, %r11d
    jmp .Lriemann
.Lm1:
    xorl %r9d, %r9d
    movl $1, %r11d
    jmp .Lriemann

.Lm3:
    /* left star state, S = SL */
    xorl %r9d, %r9d
    movl $3, %r11d
    movsd SLV(%rsp), %xmm8
    movsd %xmm8, SSTV(%rsp)
    subsd LS1(%rsp), %xmm8           /* SL - uL */
    movsd SLV(%rsp), %xmm9
    subsd QSV(%rsp), %xmm9           /* SL - qs */
    divsd %xmm9, %xmm8               /* r */
    movsd LS0(%rsp), %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm10, STAR0(%rsp)        /* rhoL r */
    mulsd QSV(%rsp), %xmm10
    movsd %xmm10, STAR1(%rsp)        /* rhoL r qs */
    movsd LS0(%rsp), %xmm10
    mulsd LS2(%rsp), %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm10, STAR2(%rsp)        /* rhoL vL r */
    movsd LS0(%rsp), %xmm10
    mulsd LS3(%rsp), %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm10, STAR3(%rsp)        /* rhoL wL r */
    movsd PSV(%rsp), %xmm10
    mulsd QSV(%rsp), %xmm10          /* ps*qs */
    movsd LS1(%rsp), %xmm11
    mulsd LS4(%rsp), %xmm11          /* pL uL */
    subsd %xmm11, %xmm10
    divsd %xmm9, %xmm10              /* (ps*qs - pL*uL)/(SL-qs) */
    movsd CSL4(%rsp), %xmm11
    mulsd %xmm8, %xmm11              /* EL r */
    addsd %xmm10, %xmm11
    movsd %xmm11, STAR4(%rsp)
    jmp .Lriemann

.Lm4:
    /* right star state, S = SR */
    movl $1, %r9d
    movl $4, %r11d
    movsd SRV(%rsp), %xmm8
    movsd %xmm8, SSTV(%rsp)
    subsd RS1(%rsp), %xmm8           /* SR - uR */
    movsd SRV(%rsp), %xmm9
    subsd QSV(%rsp), %xmm9           /* SR - qs */
    divsd %xmm9, %xmm8               /* r */
    movsd RS0(%rsp), %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm10, STAR0(%rsp)        /* rhoR r */
    mulsd QSV(%rsp), %xmm10
    movsd %xmm10, STAR1(%rsp)        /* rhoR r qs */
    movsd RS0(%rsp), %xmm10
    mulsd RS2(%rsp), %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm10, STAR2(%rsp)        /* rhoR vR r */
    movsd RS0(%rsp), %xmm10
    mulsd RS3(%rsp), %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm10, STAR3(%rsp)        /* rhoR wR r */
    movsd PSV(%rsp), %xmm10
    mulsd QSV(%rsp), %xmm10          /* ps*qs */
    movsd RS1(%rsp), %xmm11
    mulsd RS4(%rsp), %xmm11          /* pR uR */
    subsd %xmm11, %xmm10
    divsd %xmm9, %xmm10              /* (ps*qs - pR*uR)/(SR-qs) */
    movsd CSR4(%rsp), %xmm11
    mulsd %xmm8, %xmm11              /* ER r */
    addsd %xmm10, %xmm11
    movsd %xmm11, STAR4(%rsp)

.Lriemann:
    /* component 0: mass */
    movsd CSL0(%rsp), %xmm0
    movsd CSR0(%rsp), %xmm1
    movsd CSL1(%rsp), %xmm2          /* FL */
    movsd CSR1(%rsp), %xmm3          /* FR */
    APPLY 0, CSL0(%rsp), CSR0(%rsp), STAR0(%rsp)
    /* component 1: x-momentum */
    movsd CSL1(%rsp), %xmm0
    movsd CSR1(%rsp), %xmm1
    movsd LS1(%rsp), %xmm2
    mulsd CSL1(%rsp), %xmm2
    addsd LS4(%rsp), %xmm2           /* rhoL uL^2 + pL */
    movsd RS1(%rsp), %xmm3
    mulsd CSR1(%rsp), %xmm3
    addsd RS4(%rsp), %xmm3
    APPLY 8, CSL1(%rsp), CSR1(%rsp), STAR1(%rsp)
    /* component 2: y-momentum */
    movsd CSL2(%rsp), %xmm0
    movsd CSR2(%rsp), %xmm1
    movsd LS2(%rsp), %xmm2
    mulsd CSL1(%rsp), %xmm2          /* rhoL uL vL */
    movsd RS2(%rsp), %xmm3
    mulsd CSR1(%rsp), %xmm3
    APPLY 16, CSL2(%rsp), CSR2(%rsp), STAR2(%rsp)
    /* component 3: z-momentum */
    movsd CSL3(%rsp), %xmm0
    movsd CSR3(%rsp), %xmm1
    movsd LS3(%rsp), %xmm2
    mulsd CSL1(%rsp), %xmm2
    movsd RS3(%rsp), %xmm3
    mulsd CSR1(%rsp), %xmm3
    APPLY 24, CSL3(%rsp), CSR3(%rsp), STAR3(%rsp)
    /* component 4: energy */
    movsd CSL4(%rsp), %xmm0
    movsd CSR4(%rsp), %xmm1
    movsd CSL4(%rsp), %xmm2
    addsd LS4(%rsp), %xmm2
    mulsd LS1(%rsp), %xmm2           /* (EL+pL) uL */
    movsd CSR4(%rsp), %xmm3
    addsd RS4(%rsp), %xmm3
    mulsd RS1(%rsp), %xmm3
    APPLY 32, CSL4(%rsp), CSR4(%rsp), STAR4(%rsp)
    jmp .Lvisc

.Lzeroflux:
    movsd LC_zero(%rip), %xmm0
    movsd %xmm0, 0(%rbp)
    movsd %xmm0, 8(%rbp)
    movsd %xmm0, 16(%rbp)
    movsd %xmm0, 24(%rbp)
    movsd %xmm0, 32(%rbp)

    /* step 4: viscosity, added on every face */
.Lvisc:
    movsd CVISC(%rsp), %xmm0
    movsd -48(%rcx), %xmm1           /* uA */
    subsd 8(%rcx), %xmm1             /* - uB */
    maxsd LC_zero(%rip), %xmm1
    mulsd %xmm0, %xmm1               /* nu */
    /* rho */
    movsd -56(%rcx), %xmm2
    subsd 0(%rcx), %xmm2
    mulsd %xmm1, %xmm2
    movsd 0(%rbp), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, 0(%rbp)
    /* rho u */
    movsd -56(%rcx), %xmm2
    mulsd -48(%rcx), %xmm2
    movsd 0(%rcx), %xmm3
    mulsd 8(%rcx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd 8(%rbp), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, 8(%rbp)
    /* rho v */
    movsd -56(%rcx), %xmm2
    mulsd -40(%rcx), %xmm2
    movsd 0(%rcx), %xmm3
    mulsd 16(%rcx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd 16(%rbp), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, 16(%rbp)
    /* rho w */
    movsd -56(%rcx), %xmm2
    mulsd -32(%rcx), %xmm2
    movsd 0(%rcx), %xmm3
    mulsd 24(%rcx), %xmm3
    subsd %xmm3, %xmm2
    mulsd %xmm1, %xmm2
    movsd 24(%rbp), %xmm6
    addsd %xmm2, %xmm6
    movsd %xmm6, 24(%rbp)
    /* energy */
    movsd -48(%rcx), %xmm2
    mulsd %xmm2, %xmm2
    movsd -40(%rcx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd -32(%rcx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd -56(%rcx), %xmm4
    mulsd %xmm2, %xmm4
    mulsd LC_half(%rip), %xmm4
    addsd -8(%rcx), %xmm4            /* conserved energy of A */
    movsd 0(%rcx), %xmm2
    mulsd %xmm2, %xmm2
    movsd 8(%rcx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 16(%rcx), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 0(%rcx), %xmm5
    mulsd %xmm2, %xmm5
    mulsd LC_half(%rip), %xmm5
    addsd 48(%rcx), %xmm5            /* conserved energy of B */
    subsd %xmm5, %xmm4
    mulsd %xmm1, %xmm4
    movsd 32(%rbp), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, 32(%rbp)

    /* next face */
    addq $40, %rbp
    addq $56, %rcx
    incq %rbx
    cmpq %r13, %rbx
    jle .Lface_loop

.Ldone:
    addq $FRAMESZ, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size spark_faceflux, .-spark_faceflux
