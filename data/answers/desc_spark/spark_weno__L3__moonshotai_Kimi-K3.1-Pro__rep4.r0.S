        .section .rodata
        .p2align 4
.Labs_mask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .p2align 3
.LCthree:
        .double 3.0
.LCfour:
        .double 4.0
.LCfive:
        .double 5.0
.LCseven:
        .double 7.0
.LCeleven:
        .double 11.0
.LCthirteen_twelfths:
        .double 1.0833333333333333333
.LCquarter:
        .double 0.25
.LCone_sixth:
        .double 0.16666666666666666667
.LCepsilon:
        .double 1.0e-36
.LCone:
        .double 1.0
.LCzero_point_one:
        .double 0.1
.LCzero_point_six:
        .double 0.6
.LCzero_point_three:
        .double 0.3

        .text
        .p2align 4
        .globl  spark_weno
        .type   spark_weno, @function

spark_weno:
        /*
         * Arguments:
         *   rdi  = n
         *   rsi  = q
         *   rdx  = flat
         *   xmm0 = smalldens
         *   xmm1 = smallpres
         *   rcx  = qm
         *   r8   = qp
         *
         * During reconstruction:
         *   xmm2-xmm6   = s0-s4
         *   xmm7-xmm9   = smoothness values, later temporaries
         *   xmm12-xmm14 = c1-c3
         */

        movq    %rdi, %r9                 /* remaining cell count */

.Lcell_loop:
        xorl    %r10d, %r10d              /* variable number, 0 through 6 */

.Lvariable_loop:
        /* Load the five-cell stencil for this variable. */
        movsd     0(%rsi,%r10,8), %xmm2   /* s0 */
        movsd    56(%rsi,%r10,8), %xmm3   /* s1 */
        movsd   112(%rsi,%r10,8), %xmm4   /* s2 */
        movsd   168(%rsi,%r10,8), %xmm5   /* s3 */
        movsd   224(%rsi,%r10,8), %xmm6   /* s4 */

        /*
         * b1 = 13/12 * (s0 - 2*s1 + s2)^2
         *      + 1/4 * (s0 - 4*s1 + 3*s2)^2
         */
        movsd   %xmm2, %xmm7
        movsd   %xmm3, %xmm10
        addsd   %xmm10, %xmm10
        subsd   %xmm10, %xmm7
        addsd   %xmm4, %xmm7
        mulsd   %xmm7, %xmm7
        mulsd   .LCthirteen_twelfths(%rip), %xmm7

        movsd   %xmm2, %xmm10
        movsd   %xmm3, %xmm11
        mulsd   .LCfour(%rip), %xmm11
        subsd   %xmm11, %xmm10
        movsd   %xmm4, %xmm11
        mulsd   .LCthree(%rip), %xmm11
        addsd   %xmm11, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   .LCquarter(%rip), %xmm10
        addsd   %xmm10, %xmm7

        /*
         * b2 = 13/12 * (s1 - 2*s2 + s3)^2
         *      + 1/4 * (s1 - s3)^2
         */
        movsd   %xmm3, %xmm8
        movsd   %xmm4, %xmm10
        addsd   %xmm10, %xmm10
        subsd   %xmm10, %xmm8
        addsd   %xmm5, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LCthirteen_twelfths(%rip), %xmm8

        movsd   %xmm3, %xmm10
        subsd   %xmm5, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   .LCquarter(%rip), %xmm10
        addsd   %xmm10, %xmm8

        /*
         * b3 = 13/12 * (s2 - 2*s3 + s4)^2
         *      + 1/4 * (3*s2 - 4*s3 + s4)^2
         */
        movsd   %xmm4, %xmm9
        movsd   %xmm5, %xmm10
        addsd   %xmm10, %xmm10
        subsd   %xmm10, %xmm9
        addsd   %xmm6, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LCthirteen_twelfths(%rip), %xmm9

        movsd   %xmm4, %xmm10
        mulsd   .LCthree(%rip), %xmm10
        movsd   %xmm5, %xmm11
        mulsd   .LCfour(%rip), %xmm11
        subsd   %xmm11, %xmm10
        addsd   %xmm6, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   .LCquarter(%rip), %xmm10
        addsd   %xmm10, %xmm9

        /* tau = abs(b1-b3), followed by c1, c2 and c3. */
        movsd   %xmm7, %xmm10
        subsd   %xmm9, %xmm10
        andpd   .Labs_mask(%rip), %xmm10

        addsd   .LCepsilon(%rip), %xmm7
        addsd   .LCepsilon(%rip), %xmm8
        addsd   .LCepsilon(%rip), %xmm9

        movsd   %xmm10, %xmm12
        divsd   %xmm7, %xmm12
        addsd   .LCone(%rip), %xmm12      /* c1 */

        movsd   %xmm10, %xmm13
        divsd   %xmm8, %xmm13
        addsd   .LCone(%rip), %xmm13      /* c2 */

        movsd   %xmm10, %xmm14
        divsd   %xmm9, %xmm14
        addsd   .LCone(%rip), %xmm14      /* c3 */

        /*
         * Right face.  xmm11 accumulates the weighted numerator and
         * xmm8 accumulates the weight sum.
         *
         * First candidate: (2*s0 - 7*s1 + 11*s2)/6, weight 0.1*c1.
         */
        movsd   %xmm12, %xmm7
        mulsd   .LCzero_point_one(%rip), %xmm7
        movsd   %xmm7, %xmm8

        movsd   %xmm2, %xmm15
        addsd   %xmm15, %xmm15
        movsd   %xmm3, %xmm10
        mulsd   .LCseven(%rip), %xmm10
        subsd   %xmm10, %xmm15
        movsd   %xmm4, %xmm10
        mulsd   .LCeleven(%rip), %xmm10
        addsd   %xmm10, %xmm15
        mulsd   .LCone_sixth(%rip), %xmm15
        mulsd   %xmm7, %xmm15
        movsd   %xmm15, %xmm11

        /* Second candidate: (-s1 + 5*s2 + 2*s3)/6, weight 0.6*c2. */
        movsd   %xmm13, %xmm7
        mulsd   .LCzero_point_six(%rip), %xmm7
        addsd   %xmm7, %xmm8

        movsd   %xmm4, %xmm15
        mulsd   .LCfive(%rip), %xmm15
        subsd   %xmm3, %xmm15
        movsd   %xmm5, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm15
        mulsd   .LCone_sixth(%rip), %xmm15
        mulsd   %xmm7, %xmm15
        addsd   %xmm15, %xmm11

        /* Third candidate: (2*s2 + 5*s3 - s4)/6, weight 0.3*c3. */
        movsd   %xmm14, %xmm7
        mulsd   .LCzero_point_three(%rip), %xmm7
        addsd   %xmm7, %xmm8

        movsd   %xmm4, %xmm15
        addsd   %xmm15, %xmm15
        movsd   %xmm5, %xmm10
        mulsd   .LCfive(%rip), %xmm10
        addsd   %xmm10, %xmm15
        subsd   %xmm6, %xmm15
        mulsd   .LCone_sixth(%rip), %xmm15
        mulsd   %xmm7, %xmm15
        addsd   %xmm15, %xmm11

        /* Normalize and mix the right face with the cell value. */
        divsd   %xmm8, %xmm11
        movsd   (%rdx), %xmm15            /* flat[i] */
        movsd   .LCone(%rip), %xmm10
        subsd   %xmm15, %xmm10            /* 1-flat[i] */
        mulsd   %xmm15, %xmm11
        mulsd   %xmm4, %xmm10
        addsd   %xmm10, %xmm11            /* final right-face value */

        /*
         * Left face.  The right-face value remains in xmm11.
         * xmm9 accumulates the numerator and xmm8 the weight sum.
         *
         * First candidate: (-s0 + 5*s1 + 2*s2)/6, weight 0.3*c1.
         */
        movsd   %xmm12, %xmm7
        mulsd   .LCzero_point_three(%rip), %xmm7
        movsd   %xmm7, %xmm8

        movsd   %xmm3, %xmm15
        mulsd   .LCfive(%rip), %xmm15
        subsd   %xmm2, %xmm15
        movsd   %xmm4, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm15
        mulsd   .LCone_sixth(%rip), %xmm15
        mulsd   %xmm7, %xmm15
        movsd   %xmm15, %xmm9

        /* Second candidate: (2*s1 + 5*s2 - s3)/6, weight 0.6*c2. */
        movsd   %xmm13, %xmm7
        mulsd   .LCzero_point_six(%rip), %xmm7
        addsd   %xmm7, %xmm8

        movsd   %xmm3, %xmm15
        addsd   %xmm15, %xmm15
        movsd   %xmm4, %xmm10
        mulsd   .LCfive(%rip), %xmm10
        addsd   %xmm10, %xmm15
        subsd   %xmm5, %xmm15
        mulsd   .LCone_sixth(%rip), %xmm15
        mulsd   %xmm7, %xmm15
        addsd   %xmm15, %xmm9

        /* Third candidate: (11*s2 - 7*s3 + 2*s4)/6, weight 0.1*c3. */
        movsd   %xmm14, %xmm7
        mulsd   .LCzero_point_one(%rip), %xmm7
        addsd   %xmm7, %xmm8

        movsd   %xmm4, %xmm15
        mulsd   .LCeleven(%rip), %xmm15
        movsd   %xmm5, %xmm10
        mulsd   .LCseven(%rip), %xmm10
        subsd   %xmm10, %xmm15
        movsd   %xmm6, %xmm10
        addsd   %xmm10, %xmm10
        addsd   %xmm10, %xmm15
        mulsd   .LCone_sixth(%rip), %xmm15
        mulsd   %xmm7, %xmm15
        addsd   %xmm15, %xmm9

        /* Normalize and mix the left face with the cell value. */
        divsd   %xmm8, %xmm9
        movsd   (%rdx), %xmm15
        movsd   .LCone(%rip), %xmm10
        subsd   %xmm15, %xmm10
        mulsd   %xmm15, %xmm9
        mulsd   %xmm4, %xmm10
        addsd   %xmm10, %xmm9             /* final left-face value */

        /*
         * If (right-s2)*(s2-left) <= 0, replace both faces by s2.
         * "ja" keeps the reconstructed values only for a strictly
         * positive, ordered product.
         */
        movsd   %xmm11, %xmm15
        subsd   %xmm4, %xmm15
        movsd   %xmm4, %xmm10
        subsd   %xmm9, %xmm10
        mulsd   %xmm10, %xmm15
        xorpd   %xmm10, %xmm10
        ucomisd %xmm10, %xmm15
        ja      .Lfaces_ok
        movsd   %xmm4, %xmm9
        movsd   %xmm4, %xmm11

.Lfaces_ok:
        movsd   %xmm9, (%rcx,%r10,8)      /* qm: left face */
        movsd   %xmm11, (%r8,%r10,8)      /* qp: right face */

        incq    %r10
        cmpq    $7, %r10
        jne     .Lvariable_loop

        /* Enforce the density floor on both faces. */
        movsd   (%rcx), %xmm2
        maxsd   %xmm0, %xmm2
        movsd   %xmm2, (%rcx)
        movsd   (%r8), %xmm2
        maxsd   %xmm0, %xmm2
        movsd   %xmm2, (%r8)

        /* Enforce the pressure floor on both faces. */
        movsd   32(%rcx), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm2, 32(%rcx)
        movsd   32(%r8), %xmm2
        maxsd   %xmm1, %xmm2
        movsd   %xmm2, 32(%r8)

        /* Advance to the next cell. */
        addq    $56, %rsi
        addq    $8, %rdx
        addq    $56, %rcx
        addq    $56, %r8
        decq    %r9
        jne     .Lcell_loop

        ret
        .size   spark_weno, .-spark_weno

        .section .note.GNU-stack,"",@progbits
