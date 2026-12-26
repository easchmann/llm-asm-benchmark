/* void spark_weno(long n, const double *q, const double *flat,
                   double smalldens, double smallpres, double *qm, double *qp)
   Arguments: rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
              rcx = qm, r8 = qp
   Scalar AVX code; every arithmetic step follows the C evaluation order. */

        .text
        .globl  spark_weno
        .type   spark_weno, @function
spark_weno:
        testq   %rdi, %rdi
        jle     .Ldone

        vmovapd %xmm0, %xmm14              /* smalldens */
        vmovapd %xmm1, %xmm15              /* smallpres */
        xorq    %r9, %r9                   /* i = 0 */

.Lcell:
        vmovsd  (%rdx,%r9,8), %xmm12       /* f */
        vmovsd  .LONE(%rip), %xmm13
        vsubsd  %xmm12, %xmm13, %xmm13     /* 1 - f */
        xorq    %r10, %r10                 /* v = 0 */

.Lvar:
        vmovsd  (%rsi,%r10,8), %xmm0       /* s0 */
        vmovsd  56(%rsi,%r10,8), %xmm1     /* s1 */
        vmovsd  112(%rsi,%r10,8), %xmm2    /* s2 */
        vmovsd  168(%rsi,%r10,8), %xmm3    /* s3 */
        vmovsd  224(%rsi,%r10,8), %xmm4    /* s4 */

        /* b1 */
        vmulsd  .LTWO(%rip), %xmm1, %xmm5
        vsubsd  %xmm5, %xmm0, %xmm5
        vaddsd  %xmm2, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC1312(%rip), %xmm5, %xmm5
        vmulsd  .LFOUR(%rip), %xmm1, %xmm6
        vsubsd  %xmm6, %xmm0, %xmm6
        vmulsd  .LTHREE(%rip), %xmm2, %xmm7   /* 3*s2, reused for b3 */
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LQUART(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm8        /* b1 */

        /* b2 */
        vmulsd  .LTWO(%rip), %xmm2, %xmm5
        vsubsd  %xmm5, %xmm1, %xmm5
        vaddsd  %xmm3, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC1312(%rip), %xmm5, %xmm5
        vsubsd  %xmm3, %xmm1, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LQUART(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm9        /* b2 */

        /* b3 */
        vmulsd  .LTWO(%rip), %xmm3, %xmm5
        vsubsd  %xmm5, %xmm2, %xmm5
        vaddsd  %xmm4, %xmm5, %xmm5
        vmulsd  %xmm5, %xmm5, %xmm5
        vmulsd  .LC1312(%rip), %xmm5, %xmm5
        vmulsd  .LFOUR(%rip), %xmm3, %xmm6
        vsubsd  %xmm6, %xmm7, %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm6, %xmm6
        vmulsd  .LQUART(%rip), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm10       /* b3 */

        /* tau and weights */
        vsubsd  %xmm10, %xmm8, %xmm11
        vandpd  .LABS(%rip), %xmm11, %xmm11
        vaddsd  .LEPS(%rip), %xmm8, %xmm5
        vdivsd  %xmm5, %xmm11, %xmm5
        vaddsd  .LONE(%rip), %xmm5, %xmm8
        vaddsd  .LEPS(%rip), %xmm9, %xmm5
        vdivsd  %xmm5, %xmm11, %xmm5
        vaddsd  .LONE(%rip), %xmm5, %xmm9
        vaddsd  .LEPS(%rip), %xmm10, %xmm5
        vdivsd  %xmm5, %xmm11, %xmm5
        vaddsd  .LONE(%rip), %xmm5, %xmm10

        /* up */
        vmulsd  .LP1(%rip), %xmm8, %xmm5
        vmulsd  .LP6(%rip), %xmm9, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  .LP3(%rip), %xmm10, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  .LONE(%rip), %xmm11
        vdivsd  %xmm5, %xmm11, %xmm11

        vmulsd  .LP1(%rip), %xmm8, %xmm5
        vmulsd  %xmm5, %xmm11, %xmm5
        vmulsd  .LC26(%rip), %xmm0, %xmm6
        vmulsd  .LCM76(%rip), %xmm1, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  .LC116(%rip), %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm5, %xmm5

        vmulsd  .LCM16(%rip), %xmm1, %xmm7
        vmulsd  .LC56(%rip), %xmm2, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vmulsd  .LC26(%rip), %xmm3, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vmulsd  .LP6(%rip), %xmm9, %xmm6
        vmulsd  %xmm6, %xmm11, %xmm6
        vmulsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5

        vmulsd  .LC26(%rip), %xmm2, %xmm7
        vmulsd  .LC56(%rip), %xmm3, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vmulsd  .LCM16(%rip), %xmm4, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vmulsd  .LP3(%rip), %xmm10, %xmm6
        vmulsd  %xmm6, %xmm11, %xmm6
        vmulsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5

        vmulsd  %xmm5, %xmm12, %xmm5
        vmulsd  %xmm2, %xmm13, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  %xmm5, (%r8,%r10,8)

        /* um */
        vmulsd  .LP3(%rip), %xmm8, %xmm5
        vmulsd  .LP6(%rip), %xmm9, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmulsd  .LP1(%rip), %xmm10, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  .LONE(%rip), %xmm11
        vdivsd  %xmm5, %xmm11, %xmm11

        vmulsd  .LP3(%rip), %xmm8, %xmm5
        vmulsd  %xmm5, %xmm11, %xmm5
        vmulsd  .LCM16(%rip), %xmm0, %xmm6
        vmulsd  .LC56(%rip), %xmm1, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  .LC26(%rip), %xmm2, %xmm7
        vaddsd  %xmm7, %xmm6, %xmm6
        vmulsd  %xmm6, %xmm5, %xmm5

        vmulsd  .LC26(%rip), %xmm1, %xmm7
        vmulsd  .LC56(%rip), %xmm2, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vmulsd  .LCM16(%rip), %xmm3, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vmulsd  .LP6(%rip), %xmm9, %xmm6
        vmulsd  %xmm6, %xmm11, %xmm6
        vmulsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5

        vmulsd  .LC116(%rip), %xmm2, %xmm7
        vmulsd  .LCM76(%rip), %xmm3, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vmulsd  .LC26(%rip), %xmm4, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        vmulsd  .LP1(%rip), %xmm10, %xmm6
        vmulsd  %xmm6, %xmm11, %xmm6
        vmulsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5

        vmulsd  %xmm5, %xmm12, %xmm5
        vmulsd  %xmm2, %xmm13, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        vmovsd  %xmm5, (%rcx,%r10,8)

        /* monotonicity check: prod <= 0 sets both faces to s2 */
        vmovsd  (%r8,%r10,8), %xmm6
        vsubsd  %xmm2, %xmm6, %xmm6
        vsubsd  %xmm5, %xmm2, %xmm7
        vmulsd  %xmm7, %xmm6, %xmm6
        vxorpd  %xmm7, %xmm7, %xmm7
        vucomisd %xmm6, %xmm7
        jb      .Lkeep                     /* 0 < prod, or unordered */
        jp      .Lkeep
        vmovsd  %xmm2, (%r8,%r10,8)
        vmovsd  %xmm2, (%rcx,%r10,8)
.Lkeep:
        incq    %r10
        cmpq    $7, %r10
        jne     .Lvar

        /* clamps: x < small ? small : x */
        vmovsd  (%r8), %xmm0
        vmaxsd  %xmm0, %xmm14, %xmm0
        vmovsd  %xmm0, (%r8)
        vmovsd  32(%r8), %xmm0
        vmaxsd  %xmm0, %xmm15, %xmm0
        vmovsd  %xmm0, 32(%r8)
        vmovsd  (%rcx), %xmm0
        vmaxsd  %xmm0, %xmm14, %xmm0
        vmovsd  %xmm0, (%rcx)
        vmovsd  32(%rcx), %xmm0
        vmaxsd  %xmm0, %xmm15, %xmm0
        vmovsd  %xmm0, 32(%rcx)

        addq    $56, %rsi
        addq    $56, %rcx
        addq    $56, %r8
        incq    %r9
        cmpq    %rdi, %r9
        jne     .Lcell

.Ldone:
        vzeroupper
        ret
        .size   spark_weno, .-spark_weno

        .section .rodata
        .align  16
.LABS:   .quad  0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
        .align  8
.LONE:   .quad  0x3FF0000000000000
.LTWO:   .quad  0x4000000000000000
.LTHREE: .quad  0x4008000000000000
.LFOUR:  .quad  0x4010000000000000
.LQUART: .quad  0x3FD0000000000000
.LC1312: .quad  0x3FF1555555555555
.LEPS:   .double 1e-36
.LP1:    .quad  0x3FB999999999999A
.LP3:    .quad  0x3FD3333333333333
.LP6:    .quad  0x3FE3333333333333
.LC26:   .quad  0x3FD5555555555555
.LCM76:  .quad  0xBFF2AAAAAAAAAAAB
.LC116:  .quad  0x3FFD555555555555
.LCM16:  .quad  0xBFC5555555555555
.LC56:   .quad  0x3FEAAAAAAAAAAAAB

        .section .note.GNU-stack,"",@progbits
