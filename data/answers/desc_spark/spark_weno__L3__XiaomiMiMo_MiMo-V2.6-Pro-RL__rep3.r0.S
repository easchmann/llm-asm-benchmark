/*  void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 *  System V AMD64:  rdi=n  rsi=q  rdx=flat  xmm0=smalldens
 *                   xmm1=smallpres  rcx=qm  r8=qp
 *
 *  q : n+4 cells (indices -2 .. n+1), 7 doubles/cell (56 bytes).
 *      Cell j starts at q + 56*(j+2); the routine keeps a pointer to
 *      cell i in %r10, so cells i-2 .. i+2 lie at %r10-112 .. %r10+112.
 *
 *  Two adjacent variables are reconstructed at once with packed SSE2
 *  (3x width 2 + 1x width 1 for variable 6, whose upper lane is just
 *   discarded; every operation is lane independent, so this is safe).
 */

        .text

        /*  WENO2 off ld st
         *  off : byte offset of variable v inside the cell (v = off/8)
         *  ld/st : movupd (pair) or movsd (single variable)
         */
        .macro  WENO2 off ld st

        /* ---- five point stencil s0..s4 (cells i-2 .. i+2) ---- */
        \ld     \off-112(%r10), %xmm2           /* s0 */
        \ld     \off-56(%r10),  %xmm3           /* s1 */
        \ld     \off(%r10),     %xmm4           /* s2 */
        \ld     \off+56(%r10),  %xmm5           /* s3 */
        \ld     \off+112(%r10), %xmm6           /* s4 */

        /* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 */
        movapd  %xmm3, %xmm7
        mulpd   .Lk2(%rip), %xmm7               /* 2 s1 */
        movapd  %xmm2, %xmm8
        subpd   %xmm7, %xmm8
        addpd   %xmm4, %xmm8
        mulpd   %xmm8, %xmm8
        mulpd   .Lk1312(%rip), %xmm8

        movapd  %xmm3, %xmm7
        mulpd   .Lk4(%rip), %xmm7               /* 4 s1 */
        movapd  %xmm2, %xmm9
        subpd   %xmm7, %xmm9
        movapd  %xmm4, %xmm7
        mulpd   .Lk3(%rip), %xmm7               /* 3 s2 */
        addpd   %xmm7, %xmm9
        mulpd   %xmm9, %xmm9
        mulpd   .Lk025(%rip), %xmm9
        addpd   %xmm9, %xmm8                    /* b1 */

        /* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 */
        movapd  %xmm4, %xmm7
        mulpd   .Lk2(%rip), %xmm7               /* 2 s2 */
        movapd  %xmm3, %xmm12
        subpd   %xmm7, %xmm12
        addpd   %xmm5, %xmm12
        mulpd   %xmm12, %xmm12
        mulpd   .Lk1312(%rip), %xmm12

        movapd  %xmm3, %xmm7
        subpd   %xmm5, %xmm7                    /* s1 - s3 */
        mulpd   %xmm7, %xmm7
        mulpd   .Lk025(%rip), %xmm7
        addpd   %xmm7, %xmm12                   /* b2 */

        /* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 */
        movapd  %xmm5, %xmm7
        mulpd   .Lk2(%rip), %xmm7               /* 2 s3 */
        movapd  %xmm4, %xmm13
        subpd   %xmm7, %xmm13
        addpd   %xmm6, %xmm13
        mulpd   %xmm13, %xmm13
        mulpd   .Lk1312(%rip), %xmm13

        movapd  %xmm4, %xmm7
        mulpd   .Lk3(%rip), %xmm7               /* 3 s2 */
        movapd  %xmm5, %xmm9
        mulpd   .Lk4(%rip), %xmm9               /* 4 s3 */
        subpd   %xmm9, %xmm7
        addpd   %xmm6, %xmm7
        mulpd   %xmm7, %xmm7
        mulpd   .Lk025(%rip), %xmm7
        addpd   %xmm7, %xmm13                   /* b3 */

        /* tau = |b1 - b3| */
        movapd  %xmm8, %xmm7
        subpd   %xmm13, %xmm7
        andpd   .Labsmask(%rip), %xmm7

        /* c1 = 1 + tau/(b1+1e-36) */
        movapd  %xmm8, %xmm9
        addpd   .Leps(%rip), %xmm9
        movapd  %xmm7, %xmm14
        divpd   %xmm9, %xmm14
        addpd   .Lk1(%rip), %xmm14
        movapd  %xmm14, %xmm8

        /* c2 */
        movapd  %xmm12, %xmm9
        addpd   .Leps(%rip), %xmm9
        movapd  %xmm7, %xmm14
        divpd   %xmm9, %xmm14
        addpd   .Lk1(%rip), %xmm14
        movapd  %xmm14, %xmm12

        /* c3 */
        movapd  %xmm13, %xmm9
        addpd   .Leps(%rip), %xmm9
        movapd  %xmm7, %xmm14
        divpd   %xmm9, %xmm14
        addpd   .Lk1(%rip), %xmm14
        movapd  %xmm14, %xmm13

        /* =============== right face =============== */
        /* R1 = (2 s0 - 7 s1 + 11 s2)/6 */
        movapd  %xmm2, %xmm9
        mulpd   .Lk2(%rip), %xmm9
        movapd  %xmm3, %xmm14
        mulpd   .Lk7(%rip), %xmm14
        subpd   %xmm14, %xmm9
        movapd  %xmm4, %xmm14
        mulpd   .Lk11(%rip), %xmm14
        addpd   %xmm14, %xmm9
        divpd   .Lk6(%rip), %xmm9
        /* w1 = 0.1 c1 */
        movapd  %xmm8, %xmm14
        mulpd   .Lk01(%rip), %xmm14
        movapd  %xmm14, %xmm7                  /* den  = w1 */
        mulpd   %xmm9, %xmm14                  /* w1*R1 */
        movapd  %xmm14, %xmm10                 /* num */

        /* R2 = (-s1 + 5 s2 + 2 s3)/6 */
        movapd  %xmm4, %xmm9
        mulpd   .Lk5(%rip), %xmm9
        subpd   %xmm3, %xmm9
        movapd  %xmm5, %xmm14
        mulpd   .Lk2(%rip), %xmm14
        addpd   %xmm14, %xmm9
        divpd   .Lk6(%rip), %xmm9
        /* w2 = 0.6 c2 */
        movapd  %xmm12, %xmm14
        mulpd   .Lk06(%rip), %xmm14
        addpd   %xmm14, %xmm7
        mulpd   %xmm9, %xmm14
        addpd   %xmm14, %xmm10

        /* R3 = (2 s2 + 5 s3 - s4)/6 */
        movapd  %xmm5, %xmm9
        mulpd   .Lk5(%rip), %xmm9
        subpd   %xmm6, %xmm9
        movapd  %xmm4, %xmm14
        mulpd   .Lk2(%rip), %xmm14
        addpd   %xmm14, %xmm9
        divpd   .Lk6(%rip), %xmm9
        /* w3 = 0.3 c3 */
        movapd  %xmm13, %xmm14
        mulpd   .Lk03(%rip), %xmm14
        addpd   %xmm14, %xmm7
        mulpd   %xmm9, %xmm14
        addpd   %xmm14, %xmm10

        movapd  %xmm10, %xmm11
        divpd   %xmm7, %xmm11                  /* right face (raw) */

        /* =============== left face =============== */
        /* L1 = (-s0 + 5 s1 + 2 s2)/6 */
        movapd  %xmm3, %xmm9
        mulpd   .Lk5(%rip), %xmm9
        subpd   %xmm2, %xmm9
        movapd  %xmm4, %xmm14
        mulpd   .Lk2(%rip), %xmm14
        addpd   %xmm14, %xmm9
        divpd   .Lk6(%rip), %xmm9
        /* w1 = 0.3 c1 */
        movapd  %xmm8, %xmm14
        mulpd   .Lk03(%rip), %xmm14
        movapd  %xmm14, %xmm7                  /* den */
        mulpd   %xmm9, %xmm14
        movapd  %xmm14, %xmm10                 /* num */

        /* L2 = (2 s1 + 5 s2 - s3)/6 */
        movapd  %xmm3, %xmm9
        mulpd   .Lk2(%rip), %xmm9
        movapd  %xmm4, %xmm14
        mulpd   .Lk5(%rip), %xmm14
        addpd   %xmm14, %xmm9
        subpd   %xmm5, %xmm9
        divpd   .Lk6(%rip), %xmm9
        /* w2 = 0.6 c2 */
        movapd  %xmm12, %xmm14
        mulpd   .Lk06(%rip), %xmm14
        addpd   %xmm14, %xmm7
        mulpd   %xmm9, %xmm14
        addpd   %xmm14, %xmm10

        /* L3 = (11 s2 - 7 s3 + 2 s4)/6 */
        movapd  %xmm4, %xmm9
        mulpd   .Lk11(%rip), %xmm9
        movapd  %xmm5, %xmm14
        mulpd   .Lk7(%rip), %xmm14
        subpd   %xmm14, %xmm9
        movapd  %xmm6, %xmm14
        mulpd   .Lk2(%rip), %xmm14
        addpd   %xmm14, %xmm9
        divpd   .Lk6(%rip), %xmm9
        /* w3 = 0.1 c3 */
        movapd  %xmm13, %xmm14
        mulpd   .Lk01(%rip), %xmm14
        addpd   %xmm14, %xmm7
        mulpd   %xmm9, %xmm14
        addpd   %xmm14, %xmm10

        movapd  %xmm10, %xmm9
        divpd   %xmm7, %xmm9                  /* left face (raw) */

        /* ===== flatness blending : face = f*face + (1-f)*s2 ===== */
        movsd   (%r9), %xmm14
        unpcklpd %xmm14, %xmm14              /* [f f] */
        movapd  .Lk1(%rip), %xmm7
        subpd   %xmm14, %xmm7                /* 1 - f */
        mulpd   %xmm4, %xmm7                 /* (1-f) s2 */
        mulpd   %xmm14, %xmm11
        addpd   %xmm7, %xmm11                /* right  (mixed) */
        mulpd   %xmm14, %xmm9
        addpd   %xmm7, %xmm9                 /* left   (mixed) */

        /* ===== extremum test: (right-s2)*(s2-left) <= 0 -> both = s2 ===== */
        movapd  %xmm11, %xmm14
        subpd   %xmm4, %xmm14                /* right - s2 */
        movapd  %xmm4, %xmm7
        subpd   %xmm9, %xmm7                 /* s2 - left */
        mulpd   %xmm7, %xmm14                /* product */
        cmppd   $2, .Lzero(%rip), %xmm14     /* mask = (product <= 0) */

        movapd  %xmm14, %xmm7
        andpd   %xmm4, %xmm7                 /* mask & s2 */
        movapd  %xmm14, %xmm15
        andnpd  %xmm11, %xmm15               /* ~mask & right */
        orpd    %xmm7, %xmm15
        \st     %xmm15, \off(%r8)            /* qp */

        movapd  %xmm14, %xmm15
        andpd   %xmm4, %xmm15
        andnpd  %xmm9, %xmm14               /* ~mask & left */
        orpd    %xmm15, %xmm14
        \st     %xmm14, \off(%rcx)           /* qm */
        .endm

        .p2align 4
        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        testq   %rdi, %rdi
        jle     .Ldone

        leaq    112(%rsi), %r10              /* pointer to cell 0 (q + 56*2) */
        movq    %rdx, %r9                    /* flat */
        /* rcx -> qm , r8 -> qp , rdi -> counter */

.Lloop:
        WENO2   0   movupd movupd            /* variables 0,1 : density, x-vel */
        WENO2   16  movupd movupd            /* variables 2,3 : y-vel, z-vel   */
        WENO2   32  movupd movupd            /* variables 4,5 : pressure, gamma */
        WENO2   48  movsd  movsd             /* variable 6 : internal energy    */

        /* floors for density (v=0) and pressure (v=4) on both faces */
        movsd   (%rcx), %xmm2
        maxsd   %xmm0, %xmm2
        movsd   %xmm2, (%rcx)
        movsd   (%r8), %xmm2
        maxsd   %xmm0, %xmm2
        movsd   %xmm2, (%r8)

        movsd   32(%rcx), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm2, 32(%rcx)
        movsd   32(%r8), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm2, 32(%r8)

        /* next cell */
        leaq    56(%r10), %r10
        leaq    8(%r9), %r9
        leaq    56(%rcx), %rcx
        leaq    56(%r8), %r8
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_weno, .-spark_weno

        .section .rodata
        .align 16
.Lzero:     .double 0.0, 0.0
.Lk1:       .double 1.0, 1.0
.Lk2:       .double 2.0, 2.0
.Lk3:       .double 3.0, 3.0
.Lk4:       .double 4.0, 4.0
.Lk5:       .double 5.0, 5.0
.Lk6:       .double 6.0, 6.0
.Lk7:       .double 7.0, 7.0
.Lk11:      .double 11.0, 11.0
.Lk1312:    .double 1.0833333333333333, 1.0833333333333333  /* 13/12 */
.Lk025:     .double 0.25, 0.25
.Lk01:      .double 0.1, 0.1
.Lk03:      .double 0.3, 0.3
.Lk06:      .double 0.6, 0.6
.Leps:      .double 1e-36, 1e-36
.Labsmask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
