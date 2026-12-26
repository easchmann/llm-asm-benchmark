/* void spark_weno(long n, const double *q, const double *flat,
                   double smalldens, double smallpres, double *qm, double *qp)
   rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
   rcx = qm, r8 = qp */

        .section .rodata
        .align 16
.LABSMASK:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff
        .align 8
.LTWO:    .double 2.0
.LTHREE:  .double 3.0
.LFOUR:   .double 4.0
.LQUART:  .double 0.25
.LC1312:  .double 1.0833333333333333
.LEPS:    .double 1e-36
.LONE:    .double 1.0
.LC01:    .double 0.1
.LC03:    .double 0.3
.LC06:    .double 0.6
.LC26:    .double 0.3333333333333333
.LCM76:   .double -1.1666666666666667
.LC116:   .double 1.8333333333333333
.LCM16:   .double -0.16666666666666666
.LC56:    .double 0.8333333333333334

        .text
        .globl spark_weno
        .type spark_weno, @function
spark_weno:
        testq   %rdi, %rdi
        jle     .Ldone
        xorq    %rax, %rax
.Louter:
        movsd   (%rdx,%rax,8), %xmm15      /* f */
        xorq    %r9, %r9
.Linner:
        movsd   0(%rsi,%r9,8), %xmm2       /* s0 */
        movsd   56(%rsi,%r9,8), %xmm3      /* s1 */
        movsd   112(%rsi,%r9,8), %xmm4     /* s2 */
        movsd   168(%rsi,%r9,8), %xmm5     /* s3 */
        movsd   224(%rsi,%r9,8), %xmm6     /* s4 */

        /* b1 */
        movapd  %xmm3, %xmm7
        mulsd   .LTWO(%rip), %xmm7
        movapd  %xmm2, %xmm8
        subsd   %xmm7, %xmm8
        addsd   %xmm4, %xmm8
        mulsd   %xmm8, %xmm8
        mulsd   .LC1312(%rip), %xmm8
        movapd  %xmm3, %xmm7
        mulsd   .LFOUR(%rip), %xmm7
        movapd  %xmm2, %xmm9
        subsd   %xmm7, %xmm9
        movapd  %xmm4, %xmm7
        mulsd   .LTHREE(%rip), %xmm7
        addsd   %xmm7, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LQUART(%rip), %xmm9
        addsd   %xmm9, %xmm8

        /* b2 */
        movapd  %xmm4, %xmm7
        mulsd   .LTWO(%rip), %xmm7
        movapd  %xmm3, %xmm9
        subsd   %xmm7, %xmm9
        addsd   %xmm5, %xmm9
        mulsd   %xmm9, %xmm9
        mulsd   .LC1312(%rip), %xmm9
        movapd  %xmm3, %xmm10
        subsd   %xmm5, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   .LQUART(%rip), %xmm10
        addsd   %xmm10, %xmm9

        /* b3 */
        movapd  %xmm5, %xmm7
        mulsd   .LTWO(%rip), %xmm7
        movapd  %xmm4, %xmm10
        subsd   %xmm7, %xmm10
        addsd   %xmm6, %xmm10
        mulsd   %xmm10, %xmm10
        mulsd   .LC1312(%rip), %xmm10
        movapd  %xmm4, %xmm11
        mulsd   .LTHREE(%rip), %xmm11
        movapd  %xmm5, %xmm7
        mulsd   .LFOUR(%rip), %xmm7
        subsd   %xmm7, %xmm11
        addsd   %xmm6, %xmm11
        mulsd   %xmm11, %xmm11
        mulsd   .LQUART(%rip), %xmm11
        addsd   %xmm11, %xmm10

        /* tau = |b1 - b3| */
        movapd  %xmm8, %xmm11
        subsd   %xmm10, %xmm11
        andpd   .LABSMASK(%rip), %xmm11

        addsd   .LEPS(%rip), %xmm8
        movapd  %xmm11, %xmm7
        divsd   %xmm8, %xmm7
        addsd   .LONE(%rip), %xmm7
        addsd   .LEPS(%rip), %xmm9
        movapd  %xmm11, %xmm8
        divsd   %xmm9, %xmm8
        addsd   .LONE(%rip), %xmm8
        addsd   .LEPS(%rip), %xmm10
        movapd  %xmm11, %xmm9
        divsd   %xmm10, %xmm9
        addsd   .LONE(%rip), %xmm9

        /* up */
        movsd   .LC01(%rip), %xmm10
        mulsd   %xmm7, %xmm10
        movsd   .LC06(%rip), %xmm11
        mulsd   %xmm8, %xmm11
        movsd   .LC03(%rip), %xmm12
        mulsd   %xmm9, %xmm12
        movapd  %xmm10, %xmm13
        addsd   %xmm11, %xmm13
        addsd   %xmm12, %xmm13
        movsd   .LONE(%rip), %xmm14
        divsd   %xmm13, %xmm14
        mulsd   %xmm14, %xmm10
        mulsd   %xmm14, %xmm11
        mulsd   %xmm14, %xmm12
        movapd  %xmm2, %xmm13
        mulsd   .LC26(%rip), %xmm13
        movapd  %xmm3, %xmm14
        mulsd   .LCM76(%rip), %xmm14
        addsd   %xmm14, %xmm13
        movapd  %xmm4, %xmm14
        mulsd   .LC116(%rip), %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm13, %xmm10
        movapd  %xmm3, %xmm13
        mulsd   .LCM16(%rip), %xmm13
        movapd  %xmm4, %xmm14
        mulsd   .LC56(%rip), %xmm14
        addsd   %xmm14, %xmm13
        movapd  %xmm5, %xmm14
        mulsd   .LC26(%rip), %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm13, %xmm11
        movapd  %xmm4, %xmm13
        mulsd   .LC26(%rip), %xmm13
        movapd  %xmm5, %xmm14
        mulsd   .LC56(%rip), %xmm14
        addsd   %xmm14, %xmm13
        movapd  %xmm6, %xmm14
        mulsd   .LCM16(%rip), %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm13, %xmm12
        addsd   %xmm11, %xmm10
        addsd   %xmm12, %xmm10
        mulsd   %xmm15, %xmm10
        movsd   .LONE(%rip), %xmm11
        subsd   %xmm15, %xmm11
        mulsd   %xmm4, %xmm11
        addsd   %xmm11, %xmm10

        /* um */
        mulsd   .LC03(%rip), %xmm7
        mulsd   .LC06(%rip), %xmm8
        mulsd   .LC01(%rip), %xmm9
        movapd  %xmm7, %xmm11
        addsd   %xmm8, %xmm11
        addsd   %xmm9, %xmm11
        movsd   .LONE(%rip), %xmm12
        divsd   %xmm11, %xmm12
        mulsd   %xmm12, %xmm7
        mulsd   %xmm12, %xmm8
        mulsd   %xmm12, %xmm9
        movapd  %xmm2, %xmm13
        mulsd   .LCM16(%rip), %xmm13
        movapd  %xmm3, %xmm14
        mulsd   .LC56(%rip), %xmm14
        addsd   %xmm14, %xmm13
        movapd  %xmm4, %xmm14
        mulsd   .LC26(%rip), %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm13, %xmm7
        movapd  %xmm3, %xmm13
        mulsd   .LC26(%rip), %xmm13
        movapd  %xmm4, %xmm14
        mulsd   .LC56(%rip), %xmm14
        addsd   %xmm14, %xmm13
        movapd  %xmm5, %xmm14
        mulsd   .LCM16(%rip), %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm13, %xmm8
        movapd  %xmm4, %xmm13
        mulsd   .LC116(%rip), %xmm13
        movapd  %xmm5, %xmm14
        mulsd   .LCM76(%rip), %xmm14
        addsd   %xmm14, %xmm13
        movapd  %xmm6, %xmm14
        mulsd   .LC26(%rip), %xmm14
        addsd   %xmm14, %xmm13
        mulsd   %xmm13, %xmm9
        addsd   %xmm8, %xmm7
        addsd   %xmm9, %xmm7
        mulsd   %xmm15, %xmm7
        movsd   .LONE(%rip), %xmm11
        subsd   %xmm15, %xmm11
        mulsd   %xmm4, %xmm11
        addsd   %xmm11, %xmm7

        /* reset to s2 when (up - s2) * (s2 - um) <= 0 */
        movapd  %xmm10, %xmm11
        subsd   %xmm4, %xmm11
        movapd  %xmm4, %xmm12
        subsd   %xmm7, %xmm12
        mulsd   %xmm12, %xmm11
        xorpd   %xmm12, %xmm12
        comisd  %xmm11, %xmm12
        jb      .Lkeep
        movapd  %xmm4, %xmm10
        movapd  %xmm4, %xmm7
.Lkeep:
        movsd   %xmm10, (%r8,%r9,8)
        movsd   %xmm7, (%rcx,%r9,8)

        incq    %r9
        cmpq    $7, %r9
        jne     .Linner

        /* clamps */
        movsd   (%r8), %xmm2
        movapd  %xmm0, %xmm3
        maxsd   %xmm2, %xmm3
        movsd   %xmm3, (%r8)
        movsd   32(%r8), %xmm2
        movapd  %xmm1, %xmm3
        maxsd   %xmm2, %xmm3
        movsd   %xmm3, 32(%r8)
        movsd   (%rcx), %xmm2
        movapd  %xmm0, %xmm3
        maxsd   %xmm2, %xmm3
        movsd   %xmm3, (%rcx)
        movsd   32(%rcx), %xmm2
        movapd  %xmm1, %xmm3
        maxsd   %xmm2, %xmm3
        movsd   %xmm3, 32(%rcx)

        addq    $56, %rsi
        addq    $56, %r8
        addq    $56, %rcx
        incq    %rax
        cmpq    %rdi, %rax
        jne     .Louter
.Ldone:
        ret
        .size spark_weno, .-spark_weno
        .section .note.GNU-stack,"",@progbits
