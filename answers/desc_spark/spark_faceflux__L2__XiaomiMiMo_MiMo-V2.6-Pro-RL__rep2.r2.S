/*
 *  spark_faceflux -- x86-64 assembly (GNU assembler, AT&T syntax)
 *
 *  void spark_faceflux(long n, const double *q, const long *shock,
 *                      long hybrid, double tiny, double smalldens,
 *                      double smallpres, double cvisc, double *flux);
 *
 *  System V AMD64 arguments:
 *      rdi = n, rsi = q, rdx = shock, rcx = hybrid,
 *      xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc,
 *      r8  = flux
 *
 *  Stack layout (from rsp):
 *      0  tiny    8  smalldens   16 smallpres   24 cvisc   32 fC
 *      48 Pcur[7]  104 Mcur[7]  160 Pprev[7]  216 Mprev[7]
 *      272 FL[5]  320 FR[5]  368 UL[5]  416 UR[5]
 *      464 S_L   472 S_R   480 q*   488 p*   496 N_L  504 N_R
 *      512 D_L   520 D_R   552 output pointer
 *      640 ft[] base:  ft[j] at rsp + 640 + 8j,  j = -2 .. n+1
 */

        .text
        .globl  spark_faceflux
        .type   spark_faceflux, @function

spark_faceflux:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        movq    %rsp, %rbp              /* restore point */

        movq    %rdi, %r12              /* n */
        movq    %rsi, %r13              /* q */
        movq    %rdx, %r14              /* shock */
        movq    %r8,  %r15              /* flux */
        xorl    %ebx, %ebx
        testq   %rcx, %rcx
        setne   %bl                     /* hybrid != 0 */

        /* allocate 8n + 656 bytes, 16 byte aligned */
        leaq    656(,%r12,8), %rax
        addq    $15, %rax
        andq    $-16, %rax
        subq    %rax, %rsp

        movsd   %xmm0, 0(%rsp)          /* tiny */
        movsd   %xmm1, 8(%rsp)          /* smalldens */
        movsd   %xmm2, 16(%rsp)         /* smallpres */
        movsd   %xmm3, 24(%rsp)         /* cvisc */

        /* ========================================================
         *  Flattening factors ft[j], j = -2 .. n+1
         * ======================================================== */
        leaq    112(%r13), %rdi         /* &q[0] of cell -2 */
        movq    $-2, %r10               /* j */
        leaq    4(%r12), %rcx           /* n+4 values */

.Lflat:
        movsd   88(%rdi), %xmm3         /* p(j+1) */
        subsd   -24(%rdi), %xmm3        /*     - p(j-1) */
        andpd   .Labsc(%rip), %xmm3     /* dp */
        movsd   144(%rdi), %xmm4        /* p(j+2) */
        subsd   -80(%rdi), %xmm4        /*     - p(j-2) */
        andpd   .Labsc(%rip), %xmm4
        movsd   .Leta(%rip), %xmm5
        maxsd   %xmm4, %xmm5            /* max(eta, |p(j+2)-p(j-2)|) */
        movapd  %xmm3, %xmm6
        divsd   %xmm5, %xmm6            /* b */
        movsd   40(%rdi), %xmm7         /* gamma_j */
        mulsd   32(%rdi), %xmm7         /* gamma_j * p_j */
        movapd  %xmm3, %xmm8
        divsd   %xmm7, %xmm8            /* Z */

        /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) */
        movsd   .Lx085(%rip), %xmm9
        subsd   %xmm6, %xmm9            /* 0.85 - b */
        divsd   .Ld085m075(%rip), %xmm9
        minsd   .Lone(%rip), %xmm9
        maxsd   .Lzero(%rip), %xmm9

        /* ftilde_j */
        movsd   64(%rdi), %xmm0         /* u(j+1) */
        ucomisd -48(%rdi), %xmm0        /* vs u(j-1) */
        jp      .Lflat1
        jae     .Lflat1
        movsd   .Lx075(%rip), %xmm0
        subsd   %xmm8, %xmm0            /* 0.75 - Z */
        divsd   .Ld075m025(%rip), %xmm0  /* / (0.75 - 0.25) */
        minsd   .Lone(%rip), %xmm0
        maxsd   %xmm9, %xmm0            /* max(a, min(1, ...)) */
        jmp     .Lfstore
.Lflat1:
        movsd   .Lone(%rip), %xmm0
.Lfstore:
        movsd   %xmm0, 640(%rsp,%r10,8) /* ft[j] */
        addq    $1, %r10
        addq    $56, %rdi
        decq    %rcx
        jnz     .Lflat

        /* ========================================================
         *  Main loop over cells C = -1 .. n
         * ======================================================== */
        movq    $-1, %r10               /* C */
        leaq    168(%r13), %r11         /* &q[0] of cell C */
        leaq    48(%rsp), %rsi          /* Pcur  */
        leaq    104(%rsp), %rdx         /* Mcur  */
        leaq    160(%rsp), %r8          /* Pprev */
        leaq    216(%rsp), %r9          /* Mprev */

.Lcell:
        /* fC = min(ft[C-1], ft[C], ft[C+1]) */
        movsd   632(%rsp,%r10,8), %xmm0
        minsd   640(%rsp,%r10,8), %xmm0
        minsd   648(%rsp,%r10,8), %xmm0
        movsd   %xmm0, 32(%rsp)

        xorl    %ecx, %ecx              /* 8 * variable */

        /* ---------- WENO reconstruction, 7 variables ---------- */
.Lweno:
        movsd   -112(%r11,%rcx), %xmm0  /* A = q-2 */
        movsd   -56(%r11,%rcx), %xmm1   /* B = q-1 */
        movsd   0(%r11,%rcx), %xmm2     /* C0 = q0 */
        movsd   56(%r11,%rcx), %xmm3    /* D = q+1 */
        movsd   112(%r11,%rcx), %xmm4   /* E = q+2 */

        /* P1 = (1/3)q-2 - (7/6)q-1 + (11/6)q0 */
        movapd  %xmm0, %xmm5
        mulsd   .Lc13(%rip), %xmm5
        movapd  %xmm1, %xmm11
        mulsd   .Lc76(%rip), %xmm11
        subsd   %xmm11, %xmm5
        movapd  %xmm2, %xmm11
        mulsd   .Lc116(%rip), %xmm11
        addsd   %xmm11, %xmm5

        /* P2 = -(1/6)q-1 + (5/6)q0 + (1/3)q+1 */
        movapd  %xmm1, %xmm6
        mulsd   .Lcn16(%rip), %xmm6
        movapd  %xmm2, %xmm11
        mulsd   .Lc56(%rip), %xmm11
        addsd   %xmm11, %xmm6
        movapd  %xmm3, %xmm11
        mulsd   .Lc13(%rip), %xmm11
        addsd   %xmm11, %xmm6

        /* P3 = (1/3)q0 + (5/6)q+1 - (1/6)q+2 */
        movapd  %xmm2, %xmm7
        mulsd   .Lc13(%rip), %xmm7
        movapd  %xmm3, %xmm11
        mulsd   .Lc56(%rip), %xmm11
        addsd   %xmm11, %xmm7
        movapd  %xmm4, %xmm11
        mulsd   .Lc16(%rip), %xmm11
        subsd   %xmm11, %xmm7

        /* M1 = -(1/6)q-2 + (5/6)q-1 + (1/3)q0 */
        movapd  %xmm0, %xmm8
        mulsd   .Lcn16(%rip), %xmm8
        movapd  %xmm1, %xmm11
        mulsd   .Lc56(%rip), %xmm11
        addsd   %xmm11, %xmm8
        movapd  %xmm2, %xmm11
        mulsd   .Lc13(%rip), %xmm11
        addsd   %xmm11, %xmm8

        /* M2 = (1/3)q-1 + (5/6)q0 - (1/6)q+1 */
        movapd  %xmm1, %xmm9
        mulsd   .Lc13(%rip), %xmm9
        movapd  %xmm2, %xmm11
        mulsd   .Lc56(%rip), %xmm11
        addsd   %xmm11, %xmm9
        movapd  %xmm3, %xmm11
        mulsd   .Lc16(%rip), %xmm11
        subsd   %xmm11, %xmm9

        /* M3 = (11/6)q0 - (7/6)q+1 + (1/3)q+2 */
        movapd  %xmm2, %xmm10
        mulsd   .Lc116(%rip), %xmm10
        movapd  %xmm3, %xmm11
        mulsd   .Lc76(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movapd  %xmm4, %xmm11
        mulsd   .Lc13(%rip), %xmm11
        addsd   %xmm11, %xmm10

        /* beta1 */
        movapd  %xmm1, %xmm11
        addsd   %xmm11, %xmm11          /* 2B */
        movapd  %xmm0, %xmm12
        subsd   %xmm11, %xmm12
        addsd   %xmm2, %xmm12           /* q-2 - 2q-1 + q0 */
        mulsd   %xmm12, %xmm12
        mulsd   .Lc1312(%rip), %xmm12
        movapd  %xmm1, %xmm11
        mulsd   .Lc4(%rip), %xmm11      /* 4B */
        movapd  %xmm0, %xmm13
        subsd   %xmm11, %xmm13
        movapd  %xmm2, %xmm11
        mulsd   .Lc3(%rip), %xmm11      /* 3 q0 */
        addsd   %xmm11, %xmm13          /* q-2 - 4q-1 + 3q0 */
        mulsd   %xmm13, %xmm13
        mulsd   .Lc14(%rip), %xmm13
        addsd   %xmm13, %xmm12          /* beta1 */

        /* beta2 */
        movapd  %xmm2, %xmm11
        addsd   %xmm11, %xmm11          /* 2q0 */
        movapd  %xmm1, %xmm13
        subsd   %xmm11, %xmm13
        addsd   %xmm3, %xmm13           /* q-1 - 2q0 + q+1 */
        mulsd   %xmm13, %xmm13
        mulsd   .Lc1312(%rip), %xmm13
        movapd  %xmm1, %xmm11
        subsd   %xmm3, %xmm11           /* q-1 - q+1 */
        mulsd   %xmm11, %xmm11
        mulsd   .Lc14(%rip), %xmm11
        addsd   %xmm11, %xmm13          /* beta2 */

        /* beta3 */
        movapd  %xmm3, %xmm11
        addsd   %xmm11, %xmm11          /* 2q+1 */
        movapd  %xmm2, %xmm14
        subsd   %xmm11, %xmm14
        addsd   %xmm4, %xmm14           /* q0 - 2q+1 + q+2 */
        mulsd   %xmm14, %xmm14
        mulsd   .Lc1312(%rip), %xmm14
        movapd  %xmm2, %xmm11
        mulsd   .Lc3(%rip), %xmm11      /* 3 q0 */
        movapd  %xmm3, %xmm15
        mulsd   .Lc4(%rip), %xmm15      /* 4 q+1 */
        subsd   %xmm15, %xmm11
        addsd   %xmm4, %xmm11           /* 3q0 - 4q+1 + q+2 */
        mulsd   %xmm11, %xmm11
        mulsd   .Lc14(%rip), %xmm11
        addsd   %xmm11, %xmm14          /* beta3 */

        /* tau5 = |beta1 - beta3| */
        movapd  %xmm12, %xmm11
        subsd   %xmm14, %xmm11
        andpd   .Labsc(%rip), %xmm11

        /* t_k = 1 + tau5 / (beta_k + 1e-36) */
        addsd   .Leps36(%rip), %xmm12
        movapd  %xmm11, %xmm0
        divsd   %xmm12, %xmm0
        addsd   .Lone(%rip), %xmm0      /* t1 */
        addsd   .Leps36(%rip), %xmm13
        movapd  %xmm11, %xmm1
        divsd   %xmm13, %xmm1
        addsd   .Lone(%rip), %xmm1      /* t2 */
        addsd   .Leps36(%rip), %xmm14
        movapd  %xmm11, %xmm3
        divsd   %xmm14, %xmm3
        addsd   .Lone(%rip), %xmm3      /* t3 */

        /* weighted sums */
        movapd  %xmm0, %xmm11           /* .1 t1 */
        mulsd   .Lg01(%rip), %xmm11
        movapd  %xmm1, %xmm12           /* .6 t2 */
        mulsd   .Lg06(%rip), %xmm12
        movapd  %xmm3, %xmm13           /* .3 t3 */
        mulsd   .Lg03(%rip), %xmm13

        movapd  %xmm11, %xmm14
        mulsd   %xmm5, %xmm14
        movapd  %xmm12, %xmm15
        mulsd   %xmm6, %xmm15
        addsd   %xmm15, %xmm14
        movapd  %xmm13, %xmm15
        mulsd   %xmm7, %xmm15
        addsd   %xmm15, %xmm14          /* N+ */

        movapd  %xmm11, %xmm4
        addsd   %xmm12, %xmm4
        addsd   %xmm13, %xmm4           /* S+ */

        movapd  %xmm0, %xmm11
        mulsd   .Lg03(%rip), %xmm11     /* .3 t1 */
        mulsd   %xmm8, %xmm11
        movapd  %xmm12, %xmm13          /* .6 t2 */
        mulsd   %xmm9, %xmm13
        addsd   %xmm13, %xmm11
        movapd  %xmm3, %xmm13
        mulsd   .Lg01(%rip), %xmm13     /* .1 t3 */
        mulsd   %xmm10, %xmm13
        addsd   %xmm13, %xmm11          /* N- */

        movapd  %xmm0, %xmm13
        mulsd   .Lg03(%rip), %xmm13
        addsd   %xmm12, %xmm13
        movapd  %xmm3, %xmm15
        mulsd   .Lg01(%rip), %xmm15
        addsd   %xmm15, %xmm13          /* S- */

        /* q+ = fC*(N+/S+) + (1 - fC)*q0 */
        movsd   32(%rsp), %xmm5         /* fC */
        movapd  %xmm14, %xmm6
        divsd   %xmm4, %xmm6
        mulsd   %xmm5, %xmm6
        movsd   .Lone(%rip), %xmm7
        subsd   %xmm5, %xmm7
        mulsd   %xmm2, %xmm7
        addsd   %xmm7, %xmm6            /* q+ */

        /* q- = fC*(N-/S-) + (1 - fC)*q0 */
        movapd  %xmm11, %xmm7
        divsd   %xmm13, %xmm7
        mulsd   %xmm5, %xmm7
        movsd   .Lone(%rip), %xmm8
        subsd   %xmm5, %xmm8
        mulsd   %xmm2, %xmm8
        addsd   %xmm8, %xmm7            /* q- */

        /* if (q+ - q0)(q0 - q-) <= 0 then both q0 */
        movapd  %xmm6, %xmm8
        subsd   %xmm2, %xmm8
        movapd  %xmm2, %xmm9
        subsd   %xmm7, %xmm9
        mulsd   %xmm9, %xmm8
        ucomisd .Lzero(%rip), %xmm8
        jp      .Lwkeep
        ja      .Lwkeep
        movapd  %xmm2, %xmm6
        movapd  %xmm2, %xmm7
.Lwkeep:
        movsd   %xmm6, (%rsi,%rcx)      /* Q+ */
        movsd   %xmm7, (%rdx,%rcx)      /* Q- */

        addq    $8, %rcx
        cmpq    $56, %rcx
        jb      .Lweno

        /* ========================================================
         *  Face f = C  (only C >= 0),  V_L = Q+ of cell C-1 (r8),
         *  V_R = Q- of cell C (rdx)
         * ======================================================== */
        testq   %r10, %r10
        js      .Lswap

        /* clamp densities and pressures */
        movsd   0(%r8), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 0(%r8)
        movsd   32(%r8), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 32(%r8)
        movsd   0(%rdx), %xmm0
        maxsd   8(%rsp), %xmm0
        movsd   %xmm0, 0(%rdx)
        movsd   32(%rdx), %xmm0
        maxsd   16(%rsp), %xmm0
        movsd   %xmm0, 32(%rdx)

        /* output pointer: flux + 40*f */
        leaq    (%r10,%r10,4), %rax
        leaq    (%r15,%rax,8), %rax
        movq    %rax, 552(%rsp)

        /* tiny test */
        movsd   0(%rsp), %xmm14
        movsd   0(%r8), %xmm0
        ucomisd %xmm14, %xmm0
        jb      .Lfluxzero
        movsd   32(%r8), %xmm0
        ucomisd %xmm14, %xmm0
        jb      .Lfluxzero
        movsd   0(%rdx), %xmm0
        ucomisd %xmm14, %xmm0
        jb      .Lfluxzero
        movsd   32(%rdx), %xmm0
        ucomisd %xmm14, %xmm0
        jb      .Lfluxzero

        /* sound speeds */
        movsd   32(%r8), %xmm0
        mulsd   40(%r8), %xmm0
        divsd   0(%r8), %xmm0
        sqrtsd  %xmm0, %xmm0            /* cL */
        movsd   32(%rdx), %xmm1
        mulsd   40(%rdx), %xmm1
        divsd   0(%rdx), %xmm1
        sqrtsd  %xmm1, %xmm1            /* cR */

        /* S_L */
        movsd   8(%r8), %xmm2
        subsd   %xmm0, %xmm2
        movsd   8(%rdx), %xmm3
        subsd   %xmm1, %xmm3
        minsd   %xmm3, %xmm2
        movsd   %xmm2, 464(%rsp)
        /* S_R */
        movsd   8(%r8), %xmm3
        addsd   %xmm0, %xmm3
        movsd   8(%rdx), %xmm4
        addsd   %xmm1, %xmm4
        maxsd   %xmm4, %xmm3
        movsd   %xmm3, 472(%rsp)

        /* E_L */
        movsd   8(%r8), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%r8), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%r8), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   0(%r8), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   48(%r8), %xmm0
        movsd   %xmm0, 400(%rsp)        /* UL[4] */
        /* E_R */
        movsd   8(%rdx), %xmm0
        mulsd   %xmm0, %xmm0
        movsd   16(%rdx), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        movsd   24(%rdx), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        mulsd   0(%rdx), %xmm0
        mulsd   .Lhalf(%rip), %xmm0
        addsd   48(%rdx), %xmm0
        movsd   %xmm0, 448(%rsp)        /* UR[4] */

        /* U_L */
        movsd   0(%r8), %xmm0
        movsd   %xmm0, 368(%rsp)
        mulsd   8(%r8), %xmm0
        movsd   %xmm0, 376(%rsp)
        movsd   368(%rsp), %xmm0
        mulsd   16(%r8), %xmm0
        movsd   %xmm0, 384(%rsp)
        movsd   368(%rsp), %xmm0
        mulsd   24(%r8), %xmm0
        movsd   %xmm0, 392(%rsp)
        /* U_R */
        movsd   0(%rdx), %xmm0
        movsd   %xmm0, 416(%rsp)
        mulsd   8(%rdx), %xmm0
        movsd   %xmm0, 424(%rsp)
        movsd   416(%rsp), %xmm0
        mulsd   16(%rdx), %xmm0
        movsd   %xmm0, 432(%rsp)
        movsd   416(%rsp), %xmm0
        mulsd   24(%rdx), %xmm0
        movsd   %xmm0, 440(%rsp)

        /* F_L */
        movsd   376(%rsp), %xmm0        /* rho_L u_L */
        movsd   %xmm0, 272(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   8(%r8), %xmm1
        addsd   32(%r8), %xmm1
        movsd   %xmm1, 280(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   16(%r8), %xmm1
        movsd   %xmm1, 288(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   24(%r8), %xmm1
        movsd   %xmm1, 296(%rsp)
        movsd   400(%rsp), %xmm1
        addsd   32(%r8), %xmm1
        mulsd   8(%r8), %xmm1
        movsd   %xmm1, 304(%rsp)
        /* F_R */
        movsd   424(%rsp), %xmm0        /* rho_R u_R */
        movsd   %xmm0, 320(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   8(%rdx), %xmm1
        addsd   32(%rdx), %xmm1
        movsd   %xmm1, 328(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   16(%rdx), %xmm1
        movsd   %xmm1, 336(%rsp)
        movapd  %xmm0, %xmm1
        mulsd   24(%rdx), %xmm1
        movsd   %xmm1, 344(%rsp)
        movsd   448(%rsp), %xmm1
        addsd   32(%rdx), %xmm1
        mulsd   8(%rdx), %xmm1
        movsd   %xmm1, 352(%rsp)

        /* use HLL if hybrid != 0 and (shock[A] or shock[B]) */
        testq   %rbx, %rbx
        jz      .Lriem
        cmpq    $0, (%r14,%r10,8)       /* shock[A] */
        jne     .Lhll
        cmpq    $0, 8(%r14,%r10,8)      /* shock[B] */
        jne     .Lhll

        /* ---------------- two-shock Riemann solve ---------------- */
.Lriem:
        movsd   464(%rsp), %xmm0
        subsd   8(%r8), %xmm0           /* N_L */
        movsd   %xmm0, 496(%rsp)
        movsd   472(%rsp), %xmm1
        subsd   8(%rdx), %xmm1          /* N_R */
        movsd   %xmm1, 504(%rsp)

        /* denom = rho_R N_R - rho_L N_L */
        movsd   416(%rsp), %xmm2
        mulsd   %xmm1, %xmm2
        movsd   368(%rsp), %xmm3
        mulsd   %xmm0, %xmm3
        movapd  %xmm2, %xmm4
        subsd   %xmm3, %xmm4            /* denom */

        /* q* */
        movsd   424(%rsp), %xmm5
        mulsd   %xmm1, %xmm5            /* rho_R u_R N_R */
        movsd   376(%rsp), %xmm6
        mulsd   %xmm0, %xmm6            /* rho_L u_L N_L */
        subsd   %xmm6, %xmm5
        addsd   32(%r8), %xmm5
        subsd   32(%rdx), %xmm5
        divsd   %xmm4, %xmm5
        movsd   %xmm5, 480(%rsp)        /* q* */

        /* p* = rho_L N_L (q* - u_L) + p_L */
        movsd   368(%rsp), %xmm6
        mulsd   496(%rsp), %xmm6
        movsd   480(%rsp), %xmm7
        subsd   8(%r8), %xmm7
        mulsd   %xmm7, %xmm6
        addsd   32(%r8), %xmm6
        movsd   %xmm6, 488(%rsp)        /* p* */

        /* branch selection */
        movsd   464(%rsp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jae     .LoutFL                 /* S_L >= 0 */
        movsd   480(%rsp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jae     .LcondL                 /* q* >= 0 */
        movsd   472(%rsp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jae     .LcondR                 /* S_R >= 0 */
        jmp     .LoutFR

        /* F = F_L + S_L (U*_L - U_L) */
.LcondL:
        movsd   464(%rsp), %xmm0
        subsd   480(%rsp), %xmm0        /* D_L */
        movsd   %xmm0, 512(%rsp)
        movsd   368(%rsp), %xmm1
        mulsd   496(%rsp), %xmm1        /* rho_L N_L */
        movapd  %xmm1, %xmm2
        divsd   %xmm0, %xmm2            /* U*0 */
        movapd  %xmm2, %xmm3
        mulsd   480(%rsp), %xmm3        /* U*1 */
        movsd   368(%rsp), %xmm4
        mulsd   16(%r8), %xmm4
        mulsd   496(%rsp), %xmm4
        divsd   %xmm0, %xmm4            /* U*2 */
        movsd   368(%rsp), %xmm5
        mulsd   24(%r8), %xmm5
        mulsd   496(%rsp), %xmm5
        divsd   %xmm0, %xmm5            /* U*3 */
        movsd   400(%rsp), %xmm6
        mulsd   496(%rsp), %xmm6
        movsd   488(%rsp), %xmm7
        mulsd   480(%rsp), %xmm7
        addsd   %xmm7, %xmm6
        movsd   32(%r8), %xmm7
        mulsd   8(%r8), %xmm7
        subsd   %xmm7, %xmm6
        divsd   %xmm0, %xmm6            /* U*4 */

        movq    552(%rsp), %rax
        movsd   464(%rsp), %xmm7        /* S_L */

        movapd  %xmm2, %xmm8
        subsd   368(%rsp), %xmm8
        mulsd   %xmm7, %xmm8
        addsd   272(%rsp), %xmm8
        movsd   %xmm8, 0(%rax)

        movapd  %xmm3, %xmm8
        subsd   376(%rsp), %xmm8
        mulsd   %xmm7, %xmm8
        addsd   280(%rsp), %xmm8
        movsd   %xmm8, 8(%rax)

        movapd  %xmm4, %xmm8
        subsd   384(%rsp), %xmm8
        mulsd   %xmm7, %xmm8
        addsd   288(%rsp), %xmm8
        movsd   %xmm8, 16(%rax)

        movapd  %xmm5, %xmm8
        subsd   392(%rsp), %xmm8
        mulsd   %xmm7, %xmm8
        addsd   296(%rsp), %xmm8
        movsd   %xmm8, 24(%rax)

        movapd  %xmm6, %xmm8
        subsd   400(%rsp), %xmm8
        mulsd   %xmm7, %xmm8
        addsd   304(%rsp), %xmm8
        movsd   %xmm8, 32(%rax)
        jmp     .Lvisc

        /* F = F_R + S_R (U*_R - U_R) */
.LcondR:
        movsd   472(%rsp), %xmm0
        subsd   480(%rsp), %xmm0        /* D_R */
        movsd   %xmm0, 520(%rsp)
        movsd   416(%rsp), %xmm1
        mulsd   504(%rsp), %xmm1        /* rho_R N_R */
        movapd  %xmm1, %xmm2
        divsd   %xmm0, %xmm2            /* U*0 */
        movapd  %xmm2, %xmm3
        mulsd   480(%rsp), %xmm3        /* U*1 */
        movsd   416(%rsp), %xmm4
        mulsd   16(%rdx), %xmm4
        mulsd   504(%rsp), %xmm4
        divsd   %xmm0, %xmm4            /* U*2 */
        movsd   416(%rsp), %xmm5
        mulsd   24(%rdx), %xmm5
        mulsd   504(%rsp), %xmm5
        divsd   %xmm0, %xmm5            /* U*3 */
        movsd   448(%rsp), %xmm6
        mulsd   504(%rsp), %xmm6
        movsd   488(%rsp), %xmm7
        mulsd   480(%rsp), %xmm7
        addsd   %xmm7, %xmm6
        movsd   32(%rdx), %xmm7
        mulsd   8(%rdx), %xmm7
        subsd   %xmm7, %xmm6
        divsd   %xmm0, %xmm6            /* U*4 */

        movq    552(%rsp), %rax
        movsd   472(%rsp), %xmm7        /* S_R */

        movapd  %xmm2, %xmm8
        subsd   416(%rsp), %xmm8
        mulsd   %xmm7, %xmm8
        addsd   320(%rsp), %xmm8
        movsd   %xmm8, 0(%rax)

        movapd  %xmm3, %xmm8
        subsd   424(%rsp), %xmm8
        mulsd   %xmm7, %xmm8
        addsd   328(%rsp), %xmm8
        movsd   %xmm8, 8(%rax)

        movapd  %xmm4, %xmm8
        subsd   432(%rsp), %xmm8
        mulsd   %xmm7, %xmm8
        addsd   336(%rsp), %xmm8
        movsd   %xmm8, 16(%rax)

        movapd  %xmm5, %xmm8
        subsd   440(%rsp), %xmm8
        mulsd   %xmm7, %xmm8
        addsd   344(%rsp), %xmm8
        movsd   %xmm8, 24(%rax)

        movapd  %xmm6, %xmm8
        subsd   448(%rsp), %xmm8
        mulsd   %xmm7, %xmm8
        addsd   352(%rsp), %xmm8
        movsd   %xmm8, 32(%rax)
        jmp     .Lvisc

        /* ---------------- HLL ---------------- */
.Lhll:
        movsd   464(%rsp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        ja      .LoutFL                 /* S_L > 0 */
        movsd   472(%rsp), %xmm0
        ucomisd .Lzero(%rip), %xmm0
        jb      .LoutFR                 /* S_R < 0 */

        movsd   472(%rsp), %xmm0        /* S_R */
        movsd   464(%rsp), %xmm1        /* S_L */
        movapd  %xmm0, %xmm2
        mulsd   %xmm1, %xmm2            /* S_R S_L */
        movapd  %xmm0, %xmm3
        subsd   %xmm1, %xmm3            /* S_R - S_L */
        movq    552(%rsp), %rax

        movapd  %xmm0, %xmm4
        mulsd   272(%rsp), %xmm4
        movapd  %xmm1, %xmm5
        mulsd   320(%rsp), %xmm5
        subsd   %xmm5, %xmm4
        movsd   416(%rsp), %xmm5
        subsd   368(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm3, %xmm4
        movsd   %xmm4, 0(%rax)

        movapd  %xmm0, %xmm4
        mulsd   280(%rsp), %xmm4
        movapd  %xmm1, %xmm5
        mulsd   328(%rsp), %xmm5
        subsd   %xmm5, %xmm4
        movsd   424(%rsp), %xmm5
        subsd   376(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm3, %xmm4
        movsd   %xmm4, 8(%rax)

        movapd  %xmm0, %xmm4
        mulsd   288(%rsp), %xmm4
        movapd  %xmm1, %xmm5
        mulsd   336(%rsp), %xmm5
        subsd   %xmm5, %xmm4
        movsd   432(%rsp), %xmm5
        subsd   384(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm3, %xmm4
        movsd   %xmm4, 16(%rax)

        movapd  %xmm0, %xmm4
        mulsd   296(%rsp), %xmm4
        movapd  %xmm1, %xmm5
        mulsd   344(%rsp), %xmm5
        subsd   %xmm5, %xmm4
        movsd   440(%rsp), %xmm5
        subsd   392(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm3, %xmm4
        movsd   %xmm4, 24(%rax)

        movapd  %xmm0, %xmm4
        mulsd   304(%rsp), %xmm4
        movapd  %xmm1, %xmm5
        mulsd   352(%rsp), %xmm5
        subsd   %xmm5, %xmm4
        movsd   448(%rsp), %xmm5
        subsd   400(%rsp), %xmm5
        mulsd   %xmm2, %xmm5
        addsd   %xmm5, %xmm4
        divsd   %xmm3, %xmm4
        movsd   %xmm4, 32(%rax)
        jmp     .Lvisc

        /* F = F_L */
.LoutFL:
        movq    552(%rsp), %rax
        movsd   272(%rsp), %xmm0
        movsd   %xmm0, 0(%rax)
        movsd   280(%rsp), %xmm0
        movsd   %xmm0, 8(%rax)
        movsd   288(%rsp), %xmm0
        movsd   %xmm0, 16(%rax)
        movsd   296(%rsp), %xmm0
        movsd   %xmm0, 24(%rax)
        movsd   304(%rsp), %xmm0
        movsd   %xmm0, 32(%rax)
        jmp     .Lvisc

        /* F = F_R */
.LoutFR:
        movq    552(%rsp), %rax
        movsd   320(%rsp), %xmm0
        movsd   %xmm0, 0(%rax)
        movsd   328(%rsp), %xmm0
        movsd   %xmm0, 8(%rax)
        movsd   336(%rsp), %xmm0
        movsd   %xmm0, 16(%rax)
        movsd   344(%rsp), %xmm0
        movsd   %xmm0, 24(%rax)
        movsd   352(%rsp), %xmm0
        movsd   %xmm0, 32(%rax)
        jmp     .Lvisc

        /* zero Riemann flux */
.Lfluxzero:
        movq    552(%rsp), %rax
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, 0(%rax)
        movsd   %xmm0, 8(%rax)
        movsd   %xmm0, 16(%rax)
        movsd   %xmm0, 24(%rax)
        movsd   %xmm0, 32(%rax)

        /* ========================================================
         *  Artificial viscosity from raw cells A = C-1, B = C
         * ======================================================== */
.Lvisc:
        movsd   -48(%r11), %xmm0        /* u_A */
        subsd   8(%r11), %xmm0          /* u_A - u_B */
        maxsd   .Lzero(%rip), %xmm0
        mulsd   24(%rsp), %xmm0         /* nu */

        /* E^v_A */
        movsd   -48(%r11), %xmm1
        mulsd   %xmm1, %xmm1
        movsd   -40(%r11), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   -32(%r11), %xmm2
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        mulsd   -56(%r11), %xmm1
        mulsd   .Lhalf(%rip), %xmm1
        addsd   -8(%r11), %xmm1         /* Ev_A */

        /* E^v_B */
        movsd   8(%r11), %xmm2
        mulsd   %xmm2, %xmm2
        movsd   16(%r11), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        movsd   24(%r11), %xmm3
        mulsd   %xmm3, %xmm3
        addsd   %xmm3, %xmm2
        mulsd   0(%r11), %xmm2
        mulsd   .Lhalf(%rip), %xmm2
        addsd   48(%r11), %xmm2         /* Ev_B */

        leaq    (%r10,%r10,4), %rax
        leaq    (%r15,%rax,8), %rax

        /* mass: + nu (rho_A - rho_B) */
        movsd   -56(%r11), %xmm3
        subsd   0(%r11), %xmm3
        mulsd   %xmm0, %xmm3
        movsd   (%rax), %xmm4
        addsd   %xmm3, %xmm4
        movsd   %xmm4, (%rax)

        /* x-momentum: + nu (rho_A u_A - rho_B u_B) */
        movsd   -56(%r11), %xmm3
        mulsd   -48(%r11), %xmm3
        movsd   0(%r11), %xmm4
        mulsd   8(%r11), %xmm4
        subsd   %xmm4, %xmm3
        mulsd   %xmm0, %xmm3
        movsd   8(%rax), %xmm4
        addsd   %xmm3, %xmm4
        movsd   %xmm4, 8(%rax)

        /* energy: + nu (Ev_A - Ev_B) */
        subsd   %xmm2, %xmm1
        mulsd   %xmm0, %xmm1
        movsd   32(%rax), %xmm3
        addsd   %xmm1, %xmm3
        movsd   %xmm3, 32(%rax)

.Lswap:
        xchg    %r8, %rsi
        xchg    %r9, %rdx
        addq    $1, %r10
        addq    $56, %r11
        cmpq    %r10, %r12
        jge     .Lcell

        movq    %rbp, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   spark_faceflux, .-spark_faceflux

        .section .rodata
        .p2align 4
.Labsc:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .p2align 3
.Lzero:         .double 0.0
.Lone:          .double 1.0
.Lhalf:         .double 0.5
.Lc3:           .double 3.0
.Lc4:           .double 4.0
.Lc13:          .double 0.3333333333333333
.Lc16:          .double 0.16666666666666666
.Lcn16:         .double -0.16666666666666666
.Lc56:          .double 0.8333333333333334
.Lc76:          .double 1.1666666666666667
.Lc116:         .double 1.8333333333333333
.Lc1312:        .double 1.0833333333333333
.Lc14:          .double 0.25
.Ld085m075:     .double 0.09999999999999998
.Ld075m025:     .double 0.5
.Leps36:        .double 1e-36
.Leta:          .double 1e-99
.Lg01:          .double 0.1
.Lg03:          .double 0.3
.Lg06:          .double 0.6
.Lx085:         .double 0.85
.Lx075:         .double 0.75

        .section .note.GNU-stack,"",@progbits
