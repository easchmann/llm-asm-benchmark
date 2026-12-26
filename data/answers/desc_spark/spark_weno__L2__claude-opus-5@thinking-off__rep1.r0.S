/* ============================================================
 * spark_weno - WENO-Z reconstruction (scalar SSE2)
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 *  rdi = n        rsi = q        rdx = flat
 *  xmm0 = smalldens   xmm1 = smallpres
 *  rcx = qm       r8  = qp
 *
 * q has 7 doubles per cell for cells -2..n+1, the pointer addressing
 * cell -2.  Hence the 5-point stencil of cell i (cells i-2..i+2)
 * begins at q + 56*i bytes.
 * ============================================================ */

    .text
    .globl  spark_weno
    .type   spark_weno, @function

/* stack frame (relative to rsp, 128 bytes reserved):
 *    0 : a = q_{i-2}
 *    8 : b = q_{i-1}
 *   16 : c = q_{i}
 *   24 : d = q_{i+1}
 *   32 : e = q_{i+2}
 *   40 : f       (flat[i])
 *   48 : omf     (1 - f)
 *   56 : r1
 *   64 : r2
 *   72 : r3
 *   80 : smalldens
 *   88 : smallpres
 */
#define A    0
#define B    8
#define C   16
#define D   24
#define E   32
#define F   40
#define OMF 48
#define R1  56
#define R2  64
#define R3  72
#define SD  80
#define SP  88

spark_weno:
    testq   %rdi, %rdi
    jle     .Lret

    pushq   %r12
    pushq   %r13
    subq    $128, %rsp

    movsd   %xmm0, SD(%rsp)         /* smalldens */
    movsd   %xmm1, SP(%rsp)         /* smallpres */

    movq    %rdi, %r9               /* n */
    xorl    %r10d, %r10d            /* i */
    movq    %rsi, %r11              /* &q[7*i] : stencil base */

/* ---------------------------------------------------------- */
.Lcell:
    movsd   (%rdx), %xmm0           /* f */
    movsd   %xmm0, F(%rsp)
    movsd   .LCone(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, OMF(%rsp)        /* 1 - f */

    xorl    %r12d, %r12d            /* v = 0 */

.Lvar:
    leaq    (%r11,%r12,8), %r13     /* &q[7*i + v] */
    movsd     (%r13), %xmm0
    movsd   %xmm0, A(%rsp)
    movsd   56(%r13), %xmm1
    movsd   %xmm1, B(%rsp)
    movsd  112(%r13), %xmm2
    movsd   %xmm2, C(%rsp)
    movsd  168(%r13), %xmm3
    movsd   %xmm3, D(%rsp)
    movsd  224(%r13), %xmm4
    movsd   %xmm4, E(%rsp)
    /* xmm0=a xmm1=b xmm2=c xmm3=d xmm4=e */

/* ------------------------- beta1 ------------------------- */
    movapd  %xmm1, %xmm5
    addsd   %xmm5, %xmm5            /* 2b */
    movapd  %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm6            /* a - 2b + c */
    mulsd   %xmm6, %xmm6
    mulsd   .LC1312(%rip), %xmm6

    movapd  %xmm1, %xmm7
    mulsd   .LCfour(%rip), %xmm7    /* 4b */
    movapd  %xmm0, %xmm5
    subsd   %xmm7, %xmm5
    movapd  %xmm2, %xmm7
    mulsd   .LCthree(%rip), %xmm7   /* 3c */
    addsd   %xmm7, %xmm5            /* a - 4b + 3c */
    mulsd   %xmm5, %xmm5
    mulsd   .LCqtr(%rip), %xmm5
    addsd   %xmm5, %xmm6            /* xmm6 = beta1 */

/* ------------------------- beta2 ------------------------- */
    movapd  %xmm2, %xmm5
    addsd   %xmm5, %xmm5            /* 2c */
    movapd  %xmm1, %xmm7
    subsd   %xmm5, %xmm7
    addsd   %xmm3, %xmm7            /* b - 2c + d */
    mulsd   %xmm7, %xmm7
    mulsd   .LC1312(%rip), %xmm7

    movapd  %xmm1, %xmm5
    subsd   %xmm3, %xmm5            /* b - d */
    mulsd   %xmm5, %xmm5
    mulsd   .LCqtr(%rip), %xmm5
    addsd   %xmm5, %xmm7            /* xmm7 = beta2 */

/* ------------------------- beta3 ------------------------- */
    movapd  %xmm3, %xmm5
    addsd   %xmm5, %xmm5            /* 2d */
    movapd  %xmm2, %xmm8
    subsd   %xmm5, %xmm8
    addsd   %xmm4, %xmm8            /* c - 2d + e */
    mulsd   %xmm8, %xmm8
    mulsd   .LC1312(%rip), %xmm8

    movapd  %xmm2, %xmm5
    mulsd   .LCthree(%rip), %xmm5   /* 3c */
    movapd  %xmm3, %xmm9
    mulsd   .LCfour(%rip), %xmm9    /* 4d */
    subsd   %xmm9, %xmm5
    addsd   %xmm4, %xmm5            /* 3c - 4d + e */
    mulsd   %xmm5, %xmm5
    mulsd   .LCqtr(%rip), %xmm5
    addsd   %xmm5, %xmm8            /* xmm8 = beta3 */

/* ---------------- tau5 and ratios r_k -------------------- */
    movapd  %xmm6, %xmm9
    subsd   %xmm8, %xmm9
    andpd   .LCabs(%rip), %xmm9     /* tau5 */

    movsd   .LCeps(%rip), %xmm10
    addsd   %xmm10, %xmm6
    addsd   %xmm10, %xmm7
    addsd   %xmm10, %xmm8

    movsd   .LCone(%rip), %xmm11

    movapd  %xmm9, %xmm5
    divsd   %xmm6, %xmm5
    addsd   %xmm11, %xmm5
    movsd   %xmm5, R1(%rsp)         /* r1 = 1 + tau5/(beta1+eps) */

    movapd  %xmm9, %xmm5
    divsd   %xmm7, %xmm5
    addsd   %xmm11, %xmm5
    movsd   %xmm5, R2(%rsp)

    movapd  %xmm9, %xmm5
    divsd   %xmm8, %xmm5
    addsd   %xmm11, %xmm5
    movsd   %xmm5, R3(%rsp)

/* ================= right face: u+ ======================== */
    movsd   R1(%rsp), %xmm5
    mulsd   .LC01(%rip), %xmm5      /* alpha1+ */
    movsd   R2(%rsp), %xmm6
    mulsd   .LC06(%rip), %xmm6      /* alpha2+ */
    movsd   R3(%rsp), %xmm7
    mulsd   .LC03(%rip), %xmm7      /* alpha3+ */

    movapd  %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8            /* sum+ */
    divsd   %xmm8, %xmm5            /* w1+ */
    divsd   %xmm8, %xmm6            /* w2+ */
    divsd   %xmm8, %xmm7            /* w3+ */

    /* P1 = 1/3 a - 7/6 b + 11/6 c */
    movapd  %xmm0, %xmm8
    mulsd   .LC13(%rip), %xmm8
    movapd  %xmm1, %xmm9
    mulsd   .LC76(%rip), %xmm9
    subsd   %xmm9, %xmm8
    movapd  %xmm2, %xmm9
    mulsd   .LC116(%rip), %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm5, %xmm8            /* w1+ P1 */

    /* P2 = -1/6 b + 5/6 c + 1/3 d */
    movapd  %xmm2, %xmm9
    mulsd   .LC56(%rip), %xmm9
    movapd  %xmm1, %xmm10
    mulsd   .LC16(%rip), %xmm10
    subsd   %xmm10, %xmm9
    movapd  %xmm3, %xmm10
    mulsd   .LC13(%rip), %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm6, %xmm9
    addsd   %xmm9, %xmm8

    /* P3 = 1/3 c + 5/6 d - 1/6 e */
    movapd  %xmm2, %xmm9
    mulsd   .LC13(%rip), %xmm9
    movapd  %xmm3, %xmm10
    mulsd   .LC56(%rip), %xmm10
    addsd   %xmm10, %xmm9
    movapd  %xmm4, %xmm10
    mulsd   .LC16(%rip), %xmm10
    subsd   %xmm10, %xmm9
    mulsd   %xmm7, %xmm9
    addsd   %xmm9, %xmm8            /* sum_k w+_k P_k */

    mulsd   F(%rsp), %xmm8
    movsd   OMF(%rsp), %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm8            /* xmm8 = u+ */

/* ================= left face: u- ========================= */
    movsd   R1(%rsp), %xmm5
    mulsd   .LC03(%rip), %xmm5      /* alpha1- */
    movsd   R2(%rsp), %xmm6
    mulsd   .LC06(%rip), %xmm6      /* alpha2- */
    movsd   R3(%rsp), %xmm7
    mulsd   .LC01(%rip), %xmm7      /* alpha3- */

    movapd  %xmm5, %xmm9
    addsd   %xmm6, %xmm9
    addsd   %xmm7, %xmm9            /* sum- */
    divsd   %xmm9, %xmm5            /* w1- */
    divsd   %xmm9, %xmm6            /* w2- */
    divsd   %xmm9, %xmm7            /* w3- */

    /* M1 = -1/6 a + 5/6 b + 1/3 c */
    movapd  %xmm1, %xmm9
    mulsd   .LC56(%rip), %xmm9
    movapd  %xmm0, %xmm10
    mulsd   .LC16(%rip), %xmm10
    subsd   %xmm10, %xmm9
    movapd  %xmm2, %xmm10
    mulsd   .LC13(%rip), %xmm10
    addsd   %xmm10, %xmm9
    mulsd   %xmm5, %xmm9            /* w1- M1 */

    /* M2 = 1/3 b + 5/6 c - 1/6 d */
    movapd  %xmm1, %xmm10
    mulsd   .LC13(%rip), %xmm10
    movapd  %xmm2, %xmm11
    mulsd   .LC56(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movapd  %xmm3, %xmm11
    mulsd   .LC16(%rip), %xmm11
    subsd   %xmm11, %xmm10
    mulsd   %xmm6, %xmm10
    addsd   %xmm10, %xmm9

    /* M3 = 11/6 c - 7/6 d + 1/3 e */
    movapd  %xmm2, %xmm10
    mulsd   .LC116(%rip), %xmm10
    movapd  %xmm3, %xmm11
    mulsd   .LC76(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movapd  %xmm4, %xmm11
    mulsd   .LC13(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm7, %xmm10
    addsd   %xmm10, %xmm9           /* sum_k w-_k M_k */

    mulsd   F(%rsp), %xmm9
    movsd   OMF(%rsp), %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9           /* xmm9 = u- */

/* ---- if (u+ - c)*(c - u-) <= 0  then  u+ = u- = c ---- */
    movapd  %xmm8, %xmm5
    subsd   %xmm2, %xmm5            /* u+ - c */
    movapd  %xmm2, %xmm6
    subsd   %xmm9, %xmm6            /* c - u- */
    mulsd   %xmm6, %xmm5            /* product */
    xorpd   %xmm7, %xmm7
    cmpltpd %xmm5, %xmm7            /* mask = (0 < product) ? ~0 : 0 */

    andpd   %xmm7, %xmm8            /* keep u+ where mask set */
    andpd   %xmm7, %xmm9            /* keep u- where mask set */
    movapd  %xmm7, %xmm6
    andnpd  %xmm2, %xmm6            /* c where mask clear */
    orpd    %xmm6, %xmm8
    orpd    %xmm6, %xmm9

/* ---- positivity floors: v==0 -> rho, v==4 -> pressure ---- */
    testq   %r12, %r12
    jne     .Lmaybe_p
    movsd   SD(%rsp), %xmm5
    maxsd   %xmm5, %xmm8
    maxsd   %xmm5, %xmm9
    jmp     .Lstore
.Lmaybe_p:
    cmpq    $4, %r12
    jne     .Lstore
    movsd   SP(%rsp), %xmm5
    maxsd   %xmm5, %xmm8
    maxsd   %xmm5, %xmm9

.Lstore:
    movsd   %xmm9, (%rcx,%r12,8)    /* qm[7*i+v] = u- */
    movsd   %xmm8, (%r8,%r12,8)     /* qp[7*i+v] = u+ */

    incq    %r12
    cmpq    $7, %r12
    jb      .Lvar

    addq    $56, %rcx               /* qm += 7 */
    addq    $56, %r8                /* qp += 7 */
    addq    $56, %r11               /* stencil base += 7 */
    addq    $8,  %rdx               /* flat += 1 */
    incq    %r10
    cmpq    %r9, %r10
    jb      .Lcell

    addq    $128, %rsp
    popq    %r13
    popq    %r12
.Lret:
    ret
    .size   spark_weno, .-spark_weno

/* ---------------------- constants ---------------------- */
    .section .rodata
    .align  16
.LCabs:   .quad 0x7fffffffffffffff
          .quad 0x7fffffffffffffff
    .align 8
.LCone:   .double 1.0
.LCqtr:   .double 0.25
.LCthree: .double 3.0
.LCfour:  .double 4.0
.LC1312:  .double 1.0833333333333333333333333333333333  /* 13/12 */
.LC13:    .double 0.3333333333333333333333333333333333  /*  1/3  */
.LC16:    .double 0.1666666666666666666666666666666667  /*  1/6  */
.LC56:    .double 0.8333333333333333333333333333333333  /*  5/6  */
.LC76:    .double 1.1666666666666666666666666666666667  /*  7/6  */
.LC116:   .double 1.8333333333333333333333333333333333  /* 11/6  */
.LC01:    .double 0.1
.LC06:    .double 0.6
.LC03:    .double 0.3
.LCeps:   .double 1e-36

    .section .note.GNU-stack,"",@progbits
