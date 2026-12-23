    .text
    .p2align 4
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    /*
     * Arguments:
     *   rdi   n
     *   rsi   q
     *   rdx   flat
     *   xmm0  smalldens
     *   xmm1  smallpres
     *   rcx   qm
     *   r8    qp
     *
     * Local stack slots:
     *    0(%rsp)  smalldens
     *    8(%rsp)  smallpres
     *   16(%rsp)  f for the current cell
     */
    subq    $24, %rsp
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)

.Lcell_loop:
    movsd   (%rdx), %xmm13
    movsd   %xmm13, 16(%rsp)
    xorl    %r9d, %r9d             /* byte offset of variable v */

.Lvariable_loop:
    /* s0 through s4 = Q(i-2,v) through Q(i+2,v). */
    movsd     0(%rsi,%r9), %xmm2
    movsd    56(%rsi,%r9), %xmm3
    movsd   112(%rsi,%r9), %xmm4
    movsd   168(%rsi,%r9), %xmm5
    movsd   224(%rsi,%r9), %xmm6

    /* b1: t = s0 - 2*s1 + s2, u = s0 - 4*s1 + 3*s2. */
    movsd   %xmm2, %xmm10
    movsd   %xmm3, %xmm11
    mulsd   .Lc_two(%rip), %xmm11
    subsd   %xmm11, %xmm10
    addsd   %xmm4, %xmm10

    movsd   %xmm2, %xmm11
    movsd   %xmm3, %xmm12
    mulsd   .Lc_four(%rip), %xmm12
    subsd   %xmm12, %xmm11
    movsd   %xmm4, %xmm12
    mulsd   .Lc_three(%rip), %xmm12
    addsd   %xmm12, %xmm11

    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    mulsd   .Lc_13_12(%rip), %xmm10
    mulsd   .Lc_quarter(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, %xmm7         /* b1 */

    /* b2: t = s1 - 2*s2 + s3, u = s1 - s3. */
    movsd   %xmm3, %xmm10
    movsd   %xmm4, %xmm11
    mulsd   .Lc_two(%rip), %xmm11
    subsd   %xmm11, %xmm10
    addsd   %xmm5, %xmm10

    movsd   %xmm3, %xmm11
    subsd   %xmm5, %xmm11

    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    mulsd   .Lc_13_12(%rip), %xmm10
    mulsd   .Lc_quarter(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, %xmm8         /* b2 */

    /* b3: t = s2 - 2*s3 + s4, u = 3*s2 - 4*s3 + s4. */
    movsd   %xmm4, %xmm10
    movsd   %xmm5, %xmm11
    mulsd   .Lc_two(%rip), %xmm11
    subsd   %xmm11, %xmm10
    addsd   %xmm6, %xmm10

    movsd   %xmm4, %xmm11
    mulsd   .Lc_three(%rip), %xmm11
    movsd   %xmm5, %xmm12
    mulsd   .Lc_four(%rip), %xmm12
    subsd   %xmm12, %xmm11
    addsd   %xmm6, %xmm11

    mulsd   %xmm10, %xmm10
    mulsd   %xmm11, %xmm11
    mulsd   .Lc_13_12(%rip), %xmm10
    mulsd   .Lc_quarter(%rip), %xmm11
    addsd   %xmm11, %xmm10
    movsd   %xmm10, %xmm9         /* b3 */

    /* tau = fabs(b1-b3). */
    movsd   %xmm7, %xmm13
    subsd   %xmm9, %xmm13
    andpd   .Lc_abs_mask(%rip), %xmm13

    /* b1 = 1 + tau/(b1+1e-36). */
    movsd   %xmm7, %xmm10
    addsd   .Lc_epsilon(%rip), %xmm10
    movsd   %xmm13, %xmm11
    divsd   %xmm10, %xmm11
    addsd   .Lc_one(%rip), %xmm11
    movsd   %xmm11, %xmm7

    /* b2 = 1 + tau/(b2+1e-36). */
    movsd   %xmm8, %xmm10
    addsd   .Lc_epsilon(%rip), %xmm10
    movsd   %xmm13, %xmm11
    divsd   %xmm10, %xmm11
    addsd   .Lc_one(%rip), %xmm11
    movsd   %xmm11, %xmm8

    /* b3 = 1 + tau/(b3+1e-36). */
    movsd   %xmm9, %xmm10
    addsd   .Lc_epsilon(%rip), %xmm10
    movsd   %xmm13, %xmm11
    divsd   %xmm10, %xmm11
    addsd   .Lc_one(%rip), %xmm11
    movsd   %xmm11, %xmm9

    /* Right-face weights: a1=.1*b1, a2=.6*b2, a3=.3*b3. */
    movsd   %xmm7, %xmm10
    mulsd   .Lc_point1(%rip), %xmm10
    movsd   %xmm8, %xmm11
    mulsd   .Lc_point6(%rip), %xmm11
    movsd   %xmm9, %xmm12
    mulsd   .Lc_point3(%rip), %xmm12

    movsd   %xmm10, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13
    movsd   .Lc_one(%rip), %xmm0
    divsd   %xmm13, %xmm0         /* inv */

    mulsd   %xmm0, %xmm10         /* inv*a1 */
    mulsd   %xmm0, %xmm11         /* inv*a2 */
    mulsd   %xmm0, %xmm12         /* inv*a3 */

    /* First right-face candidate:
       (2/6)*s0 - (7/6)*s1 + (11/6)*s2. */
    movsd   %xmm2, %xmm13
    mulsd   .Lc_2_6(%rip), %xmm13
    movsd   %xmm3, %xmm14
    mulsd   .Lc_m7_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm4, %xmm14
    mulsd   .Lc_11_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm10, %xmm13

    /* Second right-face candidate:
       -(1/6)*s1 + (5/6)*s2 + (2/6)*s3. */
    movsd   %xmm3, %xmm14
    mulsd   .Lc_m1_6(%rip), %xmm14
    movsd   %xmm4, %xmm15
    mulsd   .Lc_5_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm5, %xmm15
    mulsd   .Lc_2_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm13

    /* Third right-face candidate:
       (2/6)*s2 + (5/6)*s3 - (1/6)*s4. */
    movsd   %xmm4, %xmm14
    mulsd   .Lc_2_6(%rip), %xmm14
    movsd   %xmm5, %xmm15
    mulsd   .Lc_5_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm6, %xmm15
    mulsd   .Lc_m1_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm12, %xmm14
    addsd   %xmm14, %xmm13

    /* up = f*up + (1-f)*s2. */
    movsd   16(%rsp), %xmm14
    movsd   %xmm14, %xmm15
    mulsd   %xmm13, %xmm15
    movsd   .Lc_one(%rip), %xmm13
    subsd   %xmm14, %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm15
    movsd   %xmm15, (%r8,%r9)

    /* Left-face weights: a1=.3*b1, a2=.6*b2, a3=.1*b3. */
    movsd   %xmm7, %xmm10
    mulsd   .Lc_point3(%rip), %xmm10
    movsd   %xmm8, %xmm11
    mulsd   .Lc_point6(%rip), %xmm11
    movsd   %xmm9, %xmm12
    mulsd   .Lc_point1(%rip), %xmm12

    movsd   %xmm10, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13
    movsd   .Lc_one(%rip), %xmm0
    divsd   %xmm13, %xmm0

    mulsd   %xmm0, %xmm10
    mulsd   %xmm0, %xmm11
    mulsd   %xmm0, %xmm12

    /* First left-face candidate:
       -(1/6)*s0 + (5/6)*s1 + (2/6)*s2. */
    movsd   %xmm2, %xmm13
    mulsd   .Lc_m1_6(%rip), %xmm13
    movsd   %xmm3, %xmm14
    mulsd   .Lc_5_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm4, %xmm14
    mulsd   .Lc_2_6(%rip), %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm10, %xmm13

    /* Second left-face candidate:
       (2/6)*s1 + (5/6)*s2 - (1/6)*s3. */
    movsd   %xmm3, %xmm14
    mulsd   .Lc_2_6(%rip), %xmm14
    movsd   %xmm4, %xmm15
    mulsd   .Lc_5_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm5, %xmm15
    mulsd   .Lc_m1_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm11, %xmm14
    addsd   %xmm14, %xmm13

    /* Third left-face candidate:
       (11/6)*s2 - (7/6)*s3 + (2/6)*s4. */
    movsd   %xmm4, %xmm14
    mulsd   .Lc_11_6(%rip), %xmm14
    movsd   %xmm5, %xmm15
    mulsd   .Lc_m7_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm6, %xmm15
    mulsd   .Lc_2_6(%rip), %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm12, %xmm14
    addsd   %xmm14, %xmm13

    /* um = f*um + (1-f)*s2. */
    movsd   16(%rsp), %xmm14
    movsd   %xmm14, %xmm15
    mulsd   %xmm13, %xmm15
    movsd   .Lc_one(%rip), %xmm13
    subsd   %xmm14, %xmm13
    mulsd   %xmm4, %xmm13
    addsd   %xmm13, %xmm15
    movsd   %xmm15, (%rcx,%r9)

    /* if ((up-s2)*(s2-um) <= 0), set both values to s2. */
    movsd   (%r8,%r9), %xmm10
    subsd   %xmm4, %xmm10
    movsd   %xmm4, %xmm11
    subsd   (%rcx,%r9), %xmm11
    mulsd   %xmm11, %xmm10
    xorpd   %xmm11, %xmm11
    ucomisd %xmm10, %xmm11       /* compare 0 with the product */
    jae     .Luse_center         /* ordered and product <= 0 */
    jmp     .Lvariable_done

.Luse_center:
    movsd   %xmm4, (%r8,%r9)
    movsd   %xmm4, (%rcx,%r9)

.Lvariable_done:
    addq    $8, %r9
    cmpq    $56, %r9
    jne     .Lvariable_loop

    /* Clamp qp density.  Unordered comparisons do not clamp. */
    movsd   0(%rsp), %xmm3
    movsd   (%r8), %xmm2
    ucomisd %xmm2, %xmm3
    jbe     .Lqp_dens_done
    movsd   %xmm3, (%r8)
.Lqp_dens_done:

    /* Clamp qp pressure. */
    movsd   8(%rsp), %xmm3
    movsd   32(%r8), %xmm2
    ucomisd %xmm2, %xmm3
    jbe     .Lqp_pres_done
    movsd   %xmm3, 32(%r8)
.Lqp_pres_done:

    /* Clamp qm density. */
    movsd   0(%rsp), %xmm3
    movsd   (%rcx), %xmm2
    ucomisd %xmm2, %xmm3
    jbe     .Lqm_dens_done
    movsd   %xmm3, (%rcx)
.Lqm_dens_done:

    /* Clamp qm pressure. */
    movsd   8(%rsp), %xmm3
    movsd   32(%rcx), %xmm2
    ucomisd %xmm2, %xmm3
    jbe     .Lqm_pres_done
    movsd   %xmm3, 32(%rcx)
.Lqm_pres_done:

    addq    $56, %rsi
    addq    $8, %rdx
    addq    $56, %rcx
    addq    $56, %r8
    decq    %rdi
    jne     .Lcell_loop

    addq    $24, %rsp
    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .p2align 3
.Lc_one:
    .double 1.0
.Lc_two:
    .double 2.0
.Lc_three:
    .double 3.0
.Lc_four:
    .double 4.0
.Lc_quarter:
    .double 0.25
.Lc_13_12:
    .double 1.083333333333333333333333333333333333
.Lc_epsilon:
    .double 1.0e-36
.Lc_point1:
    .double 0.1
.Lc_point3:
    .double 0.3
.Lc_point6:
    .double 0.6
.Lc_2_6:
    .double 0.333333333333333333333333333333333333
.Lc_5_6:
    .double 0.833333333333333333333333333333333333
.Lc_11_6:
    .double 1.833333333333333333333333333333333333
.Lc_m1_6:
    .double -0.166666666666666666666666666666666667
.Lc_m7_6:
    .double -1.166666666666666666666666666666666667

    .p2align 4
.Lc_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
