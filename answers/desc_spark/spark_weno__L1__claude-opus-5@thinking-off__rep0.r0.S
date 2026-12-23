/* call-id: 975351 */
/* void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * rdi = n
 * rsi = q
 * rdx = flat
 * xmm0 = smalldens
 * xmm1 = smallpres
 * rcx = qm
 * r8  = qp
 */

        .text
        .globl  spark_weno
        .type   spark_weno, @function

spark_weno:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Ldone

        /* keep smalldens / smallpres in callee-usable xmm regs */
        movapd  %xmm0, %xmm14          /* smalldens */
        movapd  %xmm1, %xmm15          /* smallpres */

        movq    %rdi, %r9              /* n */
        movq    %rcx, %r10             /* qm */
        movq    %r8,  %r11             /* qp */
        movq    %rdx, %rbx             /* flat */

        /* base pointer for cell i-2 of cell i=0:
         *   q[7*(i-2+2)+v] = q[7*i + v]
         * so cell i's five stencil cells start at q + 7*i*8 = q + 56*i
         */
        movq    %rsi, %r12             /* running stencil base = q + 56*i */

        xorq    %r13, %r13             /* i = 0 */

.Lcell_loop:
        /* f = flat[i] */
        movsd   (%rbx,%r13,8), %xmm13  /* f */

        xorq    %r14, %r14             /* v = 0 */

.Lvar_loop:
        /* ---- load stencil s0..s4 ----
         * s_k = q[7*i + 7*k + v]  -> offset 56*k + 8*v from r12
         */
        leaq    (%r12,%r14,8), %r15

        movsd   0(%r15),   %xmm0       /* s0 */
        movsd   56(%r15),  %xmm1       /* s1 */
        movsd   112(%r15), %xmm2       /* s2 */
        movsd   168(%r15), %xmm3       /* s3 */
        movsd   224(%r15), %xmm4       /* s4 */

        /* ---------------- smoothness indicators ---------------- */

        /* b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2 */
        movapd  %xmm0, %xmm5
        movapd  %xmm1, %xmm6
        addsd   %xmm6, %xmm6           /* 2*s1 */
        subsd   %xmm6, %xmm5           /* s0 - 2*s1 */
        addsd   %xmm2, %xmm5           /* + s2 */
        mulsd   %xmm5, %xmm5
        mulsd   .LC13_12(%rip), %xmm5  /* 13/12 * (...)^2 */

        movapd  %xmm0, %xmm6
        movapd  %xmm1, %xmm7
        mulsd   .LC4(%rip), %xmm7      /* 4*s1 */
        subsd   %xmm7, %xmm6           /* s0 - 4*s1 */
        movapd  %xmm2, %xmm7
        mulsd   .LC3(%rip), %xmm7      /* 3*s2 */
        addsd   %xmm7, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC0_25(%rip), %xmm6
        addsd   %xmm6, %xmm5           /* xmm5 = b1 */

        /* b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2 */
        movapd  %xmm1, %xmm6
        movapd  %xmm2, %xmm7
        addsd   %xmm7, %xmm7
        subsd   %xmm7, %xmm6
        addsd   %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        mulsd   .LC13_12(%rip), %xmm6

        movapd  %xmm1, %xmm7
        subsd   %xmm3, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC0_25(%rip), %xmm7
        addsd   %xmm7, %xmm6           /* xmm6 = b2 */

        /* b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2 */
        movapd  %xmm2, %xmm7
        movapd  %xmm3, %xmm8
        addsd   %xmm8, %xmm8
        subsd   %xmm8, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LC13_12(%rip), %xmm7

        movapd  %xmm2, %xmm8
        mulsd   .LC3(%rip), %xmm8      /* 3*s2 */
        movapd  %xmm3, %xmm9
        mulsd   .LC4(%rip), %xmm9      /* 4*s3 */
        subsd   %xmm9, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LC0_25(%rip), %xmm8
        addsd   %xmm8, %xmm7           /* xmm7 = b3 */

        /* tau = |b1 - b3| */
        movapd  %xmm5, %xmm8
        subsd   %xmm7, %xmm8
        andpd   .LCabs(%rip), %xmm8    /* xmm8 = tau */

        /* ck = 1 + tau/(bk + 1e-36) */
        movsd   .LCeps(%rip), %xmm9

        movapd  %xmm5, %xmm10
        addsd   %xmm9, %xmm10
        movapd  %xmm8, %xmm5
        divsd   %xmm10, %xmm5
        addsd   .LC1(%rip), %xmm5      /* xmm5 = c1 */

        movapd  %xmm6, %xmm10
        addsd   %xmm9, %xmm10
        movapd  %xmm8, %xmm6
        divsd   %xmm10, %xmm6
        addsd   .LC1(%rip), %xmm6      /* xmm6 = c2 */

        movapd  %xmm7, %xmm10
        addsd   %xmm9, %xmm10
        movapd  %xmm8, %xmm7
        divsd   %xmm10, %xmm7
        addsd   .LC1(%rip), %xmm7      /* xmm7 = c3 */

        /* ---------------- candidate polynomials ---------------- */
        /* right face candidates:
         *  pr1 = (2*s0 - 7*s1 + 11*s2)/6
         *  pr2 = (-s1 + 5*s2 + 2*s3)/6
         *  pr3 = (2*s2 + 5*s3 - s4)/6
         * left face candidates:
         *  pl1 = (-s0 + 5*s1 + 2*s2)/6
         *  pl2 = (2*s1 + 5*s2 - s3)/6
         *  pl3 = (11*s2 - 7*s3 + 2*s4)/6
         */

        /* pr1 -> xmm8 */
        movapd  %xmm0, %xmm8
        addsd   %xmm8, %xmm8           /* 2*s0 */
        movapd  %xmm1, %xmm9
        mulsd   .LC7(%rip), %xmm9
        subsd   %xmm9, %xmm8
        movapd  %xmm2, %xmm9
        mulsd   .LC11(%rip), %xmm9
        addsd   %xmm9, %xmm8
        mulsd   .LC1_6(%rip), %xmm8    /* pr1 */

        /* pr2 -> xmm9 */
        movapd  %xmm2, %xmm9
        mulsd   .LC5(%rip), %xmm9
        subsd   %xmm1, %xmm9
        movapd  %xmm3, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm9
        mulsd   .LC1_6(%rip), %xmm9    /* pr2 */

        /* pr3 -> xmm10 */
        movapd  %xmm2, %xmm10
        addsd   %xmm10, %xmm10         /* 2*s2 */
        movapd  %xmm3, %xmm11
        mulsd   .LC5(%rip), %xmm11
        addsd   %xmm11, %xmm10
        subsd   %xmm4, %xmm10
        mulsd   .LC1_6(%rip), %xmm10   /* pr3 */

        /* ---- right face reconstruction ----
         * a1 = 0.1*c1, a2 = 0.6*c2, a3 = 0.3*c3
         */
        movapd  %xmm5, %xmm11
        mulsd   .LC0_1(%rip), %xmm11   /* a1 */
        movapd  %xmm6, %xmm12
        mulsd   .LC0_6(%rip), %xmm12   /* a2 */
        movapd  %xmm7, %xmm0           /* s0 no longer needed below? still needed for left */
        /* careful: s0 is in xmm0 and still needed for pl1.
         * Undo: use a different register. */
        /* restore xmm0 = s0 from memory */
        movsd   0(%r15), %xmm0

        /* compute a3 in a scratch slot on the stack-free way:
         * reuse xmm8..xmm10 after folding -> instead accumulate now. */

        /* sum = a1 + a2 + a3 ; numerator = a1*pr1 + a2*pr2 + a3*pr3 */
        movapd  %xmm11, %xmm1          /* temporarily: xmm1 held s1 */
        /* s1 also needed later -> reload later. Build with memory temp. */

        /* Use red zone for a3 */
        movapd  %xmm7, %xmm1
        mulsd   .LC0_3(%rip), %xmm1    /* a3 */

        /* numerator */
        mulsd   %xmm11, %xmm8          /* a1*pr1 */
        mulsd   %xmm12, %xmm9          /* a2*pr2 */
        mulsd   %xmm1,  %xmm10         /* a3*pr3 */
        addsd   %xmm9,  %xmm8
        addsd   %xmm10, %xmm8          /* num */

        /* denominator */
        addsd   %xmm12, %xmm11
        addsd   %xmm1,  %xmm11         /* sum */
        divsd   %xmm11, %xmm8          /* r (raw) */
        movsd   %xmm8, -8(%rsp)        /* save r in red zone */

        /* reload stencil values clobbered: s1 (xmm1) */
        movsd   56(%r15), %xmm1        /* s1 */

        /* ---- left face candidates ---- */
        /* pl1 -> xmm8 */
        movapd  %xmm1, %xmm8
        mulsd   .LC5(%rip), %xmm8      /* 5*s1 */
        subsd   %xmm0, %xmm8           /* -s0 + 5*s1 */
        movapd  %xmm2, %xmm9
        addsd   %xmm9, %xmm9
        addsd   %xmm9, %xmm8
        mulsd   .LC1_6(%rip), %xmm8    /* pl1 */

        /* pl2 -> xmm9 */
        movapd  %xmm1, %xmm9
        addsd   %xmm9, %xmm9           /* 2*s1 */
        movapd  %xmm2, %xmm10
        mulsd   .LC5(%rip), %xmm10
        addsd   %xmm10, %xmm9
        subsd   %xmm3, %xmm9
        mulsd   .LC1_6(%rip), %xmm9    /* pl2 */

        /* pl3 -> xmm10 */
        movapd  %xmm2, %xmm10
        mulsd   .LC11(%rip), %xmm10    /* 11*s2 */
        movapd  %xmm3, %xmm11
        mulsd   .LC7(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movapd  %xmm4, %xmm11
        addsd   %xmm11, %xmm11
        addsd   %xmm11, %xmm10
        mulsd   .LC1_6(%rip), %xmm10   /* pl3 */

        /* ---- left face reconstruction ----
         * a1 = 0.3*c1, a2 = 0.6*c2, a3 = 0.1*c3
         */
        movapd  %xmm5, %xmm11
        mulsd   .LC0_3(%rip), %xmm11   /* a1 */
        movapd  %xmm6, %xmm12
        mulsd   .LC0_6(%rip), %xmm12   /* a2 */
        mulsd   .LC0_1(%rip), %xmm7    /* a3 (c3 no longer needed) */

        mulsd   %xmm11, %xmm8
        mulsd   %xmm12, %xmm9
        mulsd   %xmm7,  %xmm10
        addsd   %xmm9,  %xmm8
        addsd   %xmm10, %xmm8          /* num */

        addsd   %xmm12, %xmm11
        addsd   %xmm7,  %xmm11         /* sum */
        divsd   %xmm11, %xmm8          /* l (raw) */

        /* ---- flattening: r = f*r + (1-f)*s2 ; l = f*l + (1-f)*s2 ---- */
        movsd   -8(%rsp), %xmm5        /* r raw */
        movapd  %xmm8,  %xmm6          /* l raw */

        movsd   .LC1(%rip), %xmm7
        subsd   %xmm13, %xmm7          /* 1 - f */
        movapd  %xmm2,  %xmm9
        mulsd   %xmm7,  %xmm9          /* (1-f)*s2 */

        mulsd   %xmm13, %xmm5
        addsd   %xmm9,  %xmm5          /* r */
        mulsd   %xmm13, %xmm6
        addsd   %xmm9,  %xmm6          /* l */

        /* ---- monotonicity check: (r - s2)*(s2 - l) <= 0 -> r = l = s2 ---- */
        movapd  %xmm5, %xmm7
        subsd   %xmm2, %xmm7           /* r - s2 */
        movapd  %xmm2, %xmm8
        subsd   %xmm6, %xmm8           /* s2 - l */
        mulsd   %xmm8, %xmm7           /* product */

        xorpd   %xmm9, %xmm9
        /* if !(product > 0) then clamp (handles <=0 and NaN) */
        comisd  %xmm9, %xmm7
        ja      .Lkeep
        movapd  %xmm2, %xmm5
        movapd  %xmm2, %xmm6
.Lkeep:

        /* ---- store qp[7*i+v] = r, qm[7*i+v] = l ---- */
        movq    %r13, %rax
        imulq   $7, %rax, %rax
        addq    %r14, %rax
        movsd   %xmm5, (%r11,%rax,8)   /* qp */
        movsd   %xmm6, (%r10,%rax,8)   /* qm */

        incq    %r14
        cmpq    $7, %r14
        jb      .Lvar_loop

        /* ---- floors: density (v=0) and pressure (v=4) ---- */
        movq    %r13, %rax
        imulq   $7, %rax, %rax
        leaq    (%r10,%rax,8), %rdx    /* &qm[7*i] */
        leaq    (%r11,%rax,8), %rsi    /* &qp[7*i] */

        movsd   0(%rdx), %xmm0
        maxsd   %xmm14,  %xmm0
        movsd   %xmm0, 0(%rdx)
        movsd   32(%rdx), %xmm0
        maxsd   %xmm15,   %xmm0
        movsd   %xmm0, 32(%rdx)

        movsd   0(%rsi), %xmm0
        maxsd   %xmm14,  %xmm0
        movsd   %xmm0, 0(%rsi)
        movsd   32(%rsi), %xmm0
        maxsd   %xmm15,   %xmm0
        movsd   %xmm0, 32(%rsi)

        /* advance */
        addq    $56, %r12              /* next cell's stencil base */
        incq    %r13
        cmpq    %r9, %r13
        jb      .Lcell_loop

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   spark_weno, .-spark_weno

        .section .rodata
        .align  16
.LCabs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.LC1:
        .double 1.0
.LC3:
        .double 3.0
.LC4:
        .double 4.0
.LC5:
        .double 5.0
.LC7:
        .double 7.0
.LC11:
        .double 11.0
.LC0_25:
        .double 0.25
.LC13_12:
        .double 1.0833333333333333333333333333333333
.LC1_6:
        .double 0.16666666666666666666666666666666667
.LC0_1:
        .double 0.1
.LC0_3:
        .double 0.3
.LC0_6:
        .double 0.6
.LCeps:
        .double 1.0e-36

        .section .note.GNU-stack,"",@progbits
