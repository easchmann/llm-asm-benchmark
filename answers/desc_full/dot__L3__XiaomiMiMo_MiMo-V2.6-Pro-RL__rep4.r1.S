/*
 * double dot(long n, const double *x, const double *y);
 *
 * x86-64 System V AMD64 ABI:
 *      rdi = n   (n >= 1)
 *      rsi = x
 *      rdx = y
 *      result returned in xmm0
 *
 * GNU assembler, AT&T syntax.  SSE2 / AVX / AVX2 only -- no AVX-512.
 *
 * Strategy: 8 elements per iteration in two independent 256-bit accumulators
 * (breaks the add dependency chain), then a 4 / 2 / 1 element tail.  Each tail
 * width keeps its own accumulator, because a VEX-encoded 128-bit operation
 * zeroes the upper half of its destination register.  Finally a purely local
 * horizontal reduction.
 *
 * Fixed: the 2-wide tail accumulator must be added lane-wise into the working
 * vector *before* the final horizontal sum (previously only one of its two
 * products was folded in).
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        .cfi_startproc

        /* ---- zero all accumulators ------------------------------------ */
        vxorpd  %ymm0,  %ymm0,  %ymm0      /* main accumulator A (4 doubles) */
        vxorpd  %ymm1,  %ymm1,  %ymm1      /* main accumulator B (4 doubles) */
        vxorpd  %ymm8,  %ymm8,  %ymm8      /* tail accumulator, 4-wide       */
        vxorpd  %ymm9,  %ymm9,  %ymm9      /* tail accumulator, 2-wide       */
        vxorpd  %xmm10, %xmm10, %xmm10     /* tail accumulator, 1-wide       */

        cmpq    $8, %rdi
        jb      .Ltail                      /* n < 8: the whole vector is tail */

        movq    %rdi, %r8                   /* number of 8-element blocks     */
        andq    $7, %rdi                    /* leftover (0..7) in rdi         */
        shrq    $3, %r8

        .p2align 4
.Lloop8:
        vmovupd  0(%rsi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vmovupd  0(%rdx), %ymm4
        vmovupd 32(%rdx), %ymm5
        vmulpd  %ymm4, %ymm2, %ymm2        /* x[0..3] * y[0..3]              */
        vmulpd  %ymm5, %ymm3, %ymm3        /* x[4..7] * y[4..7]              */
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %r8
        jnz     .Lloop8

        testq   %rdi, %rdi
        jz      .Lreduce

        /* ---- remainder: 4 / 2 / 1 elements ---------------------------- */
.Ltail:
        cmpq    $4, %rdi
        jb      .Ltail2
        vmovupd  0(%rsi), %ymm2
        vmovupd  0(%rdx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm8, %ymm8
        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi

.Ltail2:
        cmpq    $2, %rdi
        jb      .Ltail1
        vmovupd  0(%rsi), %xmm2
        vmovupd  0(%rdx), %xmm3
        vmulpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm9, %xmm9        /* VEX.128 clears ymm9 upper */
        addq    $16, %rsi
        addq    $16, %rdx
        subq    $2, %rdi

.Ltail1:
        testq   %rdi, %rdi
        jz      .Lreduce
        vmovsd   0(%rsi), %xmm2
        vmulsd   0(%rdx), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm10, %xmm10

        /* ---- horizontal reduction ------------------------------------- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0        /* A + B                          */
        vaddpd  %ymm8, %ymm0, %ymm0        /* + 4-wide tail                  */
        vextractf128 $1, %ymm0, %xmm1      /* high half of the 4 lanes       */
        vaddpd  %xmm1, %xmm0, %xmm0        /* xmm0 = [s0+s2, s1+s3] of x86-64 */
        vaddpd  %xmm9, %xmm0, %xmm0        /* fold BOTH lanes of the 2-wide   */
                                           /* tail into the working vector    */
        vpermilpd $1, %xmm0, %xmm1         /* swap the two lanes             */
        vaddsd  %xmm1, %xmm0, %xmm0        /* xmm0[0] = sum of every lane    */
        vaddsd  %xmm10, %xmm0, %xmm0       /* + 1-wide tail                  */

        vzeroupper
        ret

        .cfi_endproc
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
