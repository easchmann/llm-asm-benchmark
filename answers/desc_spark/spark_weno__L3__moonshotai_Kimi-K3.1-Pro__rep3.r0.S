    .section .rodata
    .p2align 3
.Lc13_12:
    .double 1.0833333333333333333333333333333333
.Lcquarter:
    .double 0.25
.Lcepsilon:
    .double 1.0e-36
.Lcone:
    .double 1.0
.Lc01:
    .double 0.1
.Lc03:
    .double 0.3
.Lc06:
    .double 0.6
.Lc4:
    .double 4.0
.Lc5:
    .double 5.0
.Lc7:
    .double 7.0
.Lc11:
    .double 11.0
.Lc1_6:
    .double 0.1666666666666666666666666666666667
    .p2align 4
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .p2align 4
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    /* Two stack slots: normalisation denominator and saved right face. */
    subq    $16, %rsp

    /* Keep the floor values while xmm0-xmm13 are used as scratch. */
    movsd   %xmm0, %xmm14              /* smalldens */
    movsd   %xmm1, %xmm15              /* smallpres */

.Lcell_loop:
    xorl    %r9d, %r9d                 /* byte offset of variable, 0..48 */

.Lvariable_loop:
    /* Load s0 through s4.  q currently addresses s0 of this cell. */
    movsd     0(%rsi,%r9), %xmm0       /* s0 */
    movsd    56(%rsi,%r9), %xmm1       /* s1 */
    movsd   112(%rsi,%r9), %xmm2       /* s2 */
    movsd   168(%rsi,%r9), %xmm3       /* s3 */
    movsd   224(%rsi,%r9), %xmm4       /* s4 */

    /*
     * b1 = 13/12*(s0 - 2*s1 + s2)^2
     *         + 1/4*(s0 - 4*s1 + 3*s2)^2
     */
    movsd   %xmm0, %xmm8
    movsd   %xmm1, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm2, %xmm8
    movsd   %xmm8, %xmm5
    mulsd   %xmm8, %xmm5
    mulsd   .Lc13_12(%rip), %xmm5

    movsd   %xmm0, %xmm8
    movsd   %xmm1, %xmm9
    mulsd   .Lc4(%rip), %xmm9
    subsd   %xmm9, %xmm8
    movsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm9
    addsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lcquarter(%rip), %xmm8
    addsd   %xmm8, %xmm5               /* b1 */

    /* b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2 */
    movsd   %xmm1, %xmm8
    movsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm3, %xmm8
    movsd   %xmm8, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   .Lc13_12(%rip), %xmm6

    movsd   %xmm1, %xmm8
    subsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lcquarter(%rip), %xmm8
    addsd   %xmm8, %xmm6               /* b2 */

    /*
     * b3 = 13/12*(s2 - 2*s3 + s4)^2
     *         + 1/4*(3*s2 - 4*s3 + s4)^2
     */
    movsd   %xmm2, %xmm8
    movsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm8, %xmm7
    mulsd   %xmm8, %xmm7
    mulsd   .Lc13_12(%rip), %xmm7

    movsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm8
    addsd   %xmm2, %xmm8               /* 3*s2 */
    movsd   %xmm3, %xmm9
    mulsd   .Lc4(%rip), %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lcquarter(%rip), %xmm8
    addsd   %xmm8, %xmm7               /* b3 */

    /* tau = abs(b1-b3), followed by c1, c2 and c3. */
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .Labs_mask(%rip), %xmm8     /* tau */

    addsd   .Lcepsilon(%rip), %xmm5
    addsd   .Lcepsilon(%rip), %xmm6
    addsd   .Lcepsilon(%rip), %xmm7

    movsd   %xmm8, %xmm9
    divsd   %xmm5, %xmm9
    addsd   .Lcone(%rip), %xmm9        /* c1 */

    movsd   %xmm8, %xmm10
    divsd   %xmm6, %xmm10
    addsd   .Lcone(%rip), %xmm10       /* c2 */

    movsd   %xmm8, %xmm11
    divsd   %xmm7, %xmm11
    addsd   .Lcone(%rip), %xmm11       /* c3 */

    /* Right-face unnormalised weights and their denominator. */
    movsd   %xmm9, %xmm5
    mulsd   .Lc01(%rip), %xmm5         /* 0.1*c1 */
    movsd   %xmm10, %xmm6
    mulsd   .Lc06(%rip), %xmm6         /* 0.6*c2 */
    movsd   %xmm11, %xmm7
    mulsd   .Lc03(%rip), %xmm7         /* 0.3*c3 */

    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    movsd   %xmm8, 0(%rsp)

    /* First right candidate: (2*s0 - 7*s1 + 11*s2)/6. */
    movsd   %xmm0, %xmm12
    addsd   %xmm12, %xmm12
    movsd   %xmm1, %xmm13
    mulsd   .Lc7(%rip), %xmm13
    subsd   %xmm13, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .Lc11(%rip), %xmm13
    addsd   %xmm13, %xmm12
    mulsd   .Lc1_6(%rip), %xmm12
    mulsd   %xmm5, %xmm12
    movsd   %xmm12, %xmm8              /* weighted sum */

    /* Second right candidate: (-s1 + 5*s2 + 2*s3)/6. */
    movsd   %xmm2, %xmm12
    mulsd   .Lc5(%rip), %xmm12
    movsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm13
    addsd   %xmm13, %xmm12
    subsd   %xmm1, %xmm12
    mulsd   .Lc1_6(%rip), %xmm12
    mulsd   %xmm6, %xmm12
    addsd   %xmm12, %xmm8

    /* Third right candidate: (2*s2 + 5*s3 - s4)/6. */
    movsd   %xmm2, %xmm12
    addsd   %xmm12, %xmm12
    movsd   %xmm3, %xmm13
    mulsd   .Lc5(%rip), %xmm13
    addsd   %xmm13, %xmm12
    subsd   %xmm4, %xmm12
    mulsd   .Lc1_6(%rip), %xmm12
    mulsd   %xmm7, %xmm12
    addsd   %xmm12, %xmm8

    divsd   0(%rsp), %xmm8
    movsd   %xmm8, 8(%rsp)             /* save right face */

    /* Left-face unnormalised weights and their denominator. */
    movsd   %xmm9, %xmm5
    mulsd   .Lc03(%rip), %xmm5         /* 0.3*c1 */
    movsd   %xmm10, %xmm6
    mulsd   .Lc06(%rip), %xmm6         /* 0.6*c2 */
    movsd   %xmm11, %xmm7
    mulsd   .Lc01(%rip), %xmm7         /* 0.1*c3 */

    movsd   %xmm5, %xmm8
    addsd   %xmm6, %xmm8
    addsd   %xmm7, %xmm8
    movsd   %xmm8, 0(%rsp)

    /* First left candidate: (-s0 + 5*s1 + 2*s2)/6. */
    movsd   %xmm1, %xmm12
    mulsd   .Lc5(%rip), %xmm12
    movsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm13
    addsd   %xmm13, %xmm12
    subsd   %xmm0, %xmm12
    mulsd   .Lc1_6(%rip), %xmm12
    mulsd   %xmm5, %xmm12
    movsd   %xmm12, %xmm8

    /* Second left candidate: (2*s1 + 5*s2 - s3)/6. */
    movsd   %xmm1, %xmm12
    addsd   %xmm12, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .Lc5(%rip), %xmm13
    addsd   %xmm13, %xmm12
    subsd   %xmm3, %xmm12
    mulsd   .Lc1_6(%rip), %xmm12
    mulsd   %xmm6, %xmm12
    addsd   %xmm12, %xmm8

    /* Third left candidate: (11*s2 - 7*s3 + 2*s4)/6. */
    movsd   %xmm2, %xmm12
    mulsd   .Lc11(%rip), %xmm12
    movsd   %xmm3, %xmm13
    mulsd   .Lc7(%rip), %xmm13
    subsd   %xmm13, %xmm12
    movsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   .Lc1_6(%rip), %xmm12
    mulsd   %xmm7, %xmm12
    addsd   %xmm12, %xmm8

    divsd   0(%rsp), %xmm8             /* left face */
    movsd   8(%rsp), %xmm9             /* right face */

    /* Mix both faces with s2 using flat[i]. */
    movsd   (%rdx), %xmm12             /* flat[i] */
    movsd   .Lcone(%rip), %xmm13
    subsd   %xmm12, %xmm13             /* 1-flat[i] */

    mulsd   %xmm12, %xmm8
    movsd   %xmm2, %xmm5
    mulsd   %xmm13, %xmm5
    addsd   %xmm5, %xmm8               /* mixed left */

    mulsd   %xmm12, %xmm9
    movsd   %xmm2, %xmm5
    mulsd   %xmm13, %xmm5
    addsd   %xmm5, %xmm9               /* mixed right */

    /* Reset both faces if (right-s2)*(s2-left) <= 0. */
    movsd   %xmm9, %xmm5
    subsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm6
    subsd   %xmm8, %xmm6
    mulsd   %xmm6, %xmm5
    xorpd   %xmm6, %xmm6
    ucomisd %xmm6, %xmm5
    ja      .Llimiter_done              /* keep only for product > 0 */
    movsd   %xmm2, %xmm8
    movsd   %xmm2, %xmm9
.Llimiter_done:

    /* Density (variable 0) and pressure (variable 4) floors. */
    testq   %r9, %r9
    jne     .Lnot_density
    maxsd   %xmm14, %xmm8
    maxsd   %xmm14, %xmm9
.Lnot_density:
    cmpq    $32, %r9
    jne     .Lnot_pressure
    maxsd   %xmm15, %xmm8
    maxsd   %xmm15, %xmm9
.Lnot_pressure:

    movsd   %xmm8, (%rcx,%r9)          /* qm: left face */
    movsd   %xmm9, (%r8,%r9)           /* qp: right face */

    addq    $8, %r9
    cmpq    $56, %r9
    jne     .Lvariable_loop

    /* Advance to the next cell. */
    addq    $56, %rsi
    addq    $8, %rdx
    addq    $56, %rcx
    addq    $56, %r8
    decq    %rdi
    jne     .Lcell_loop

    addq    $16, %rsp
    ret
    .size spark_weno, .-spark_weno

    .section .note.GNU-stack,"",@progbits
