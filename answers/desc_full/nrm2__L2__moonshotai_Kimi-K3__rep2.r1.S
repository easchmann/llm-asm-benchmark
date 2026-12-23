/*
 * double nrm2(long n, const double *x)
 *
 *   rdi = n  (number of elements, n >= 1)
 *   rsi = x  (pointer to n doubles)
 *   returns ||x||_2 = sqrt(sum x[i]^2) in xmm0
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * Uses AVX (4 doubles / vector, 16 doubles / main-loop iteration).
 *
 * NOTE: ymm0's partial sums are fully reduced to a scalar BEFORE the
 * scalar tail loop, because VEX scalar ops (vaddsd/vmulsd) zero bits
 * 255:128 of the destination register, which would otherwise wipe the
 * live high lanes of ymm0.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        vxorpd  %ymm0, %ymm0, %ymm0       /* sum accumulator 0 */
        vxorpd  %ymm1, %ymm1, %ymm1       /* sum accumulator 1 */
        vxorpd  %ymm2, %ymm2, %ymm2       /* sum accumulator 2 */
        vxorpd  %ymm3, %ymm3, %ymm3       /* sum accumulator 3 */

        movq    %rdi, %rcx
        shrq    $4, %rcx                  /* number of 16-element blocks */
        je      .Ltail4

        .p2align 4
.Lloop16:
        vmovupd   0(%rsi), %ymm4
        vmovupd  32(%rsi), %ymm5
        vmovupd  64(%rsi), %ymm6
        vmovupd  96(%rsi), %ymm7
        vmulpd  %ymm4, %ymm4, %ymm4       /* square each element */
        vmulpd  %ymm5, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm6, %ymm6
        vmulpd  %ymm7, %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0       /* accumulate */
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %rsi
        decq    %rcx
        jne     .Lloop16

        vaddpd  %ymm1, %ymm0, %ymm0       /* merge the four accumulators */
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        /* (if n < 16 we jumped here with ymm1..3 all zero, so merging
         *  was unnecessary and skipping it above is safe) */

.Ltail4:                                  /* 0..3 remaining 4-element groups */
        movq    %rdi, %rcx
        andq    $15, %rcx
        shrq    $2, %rcx
        je      .Lreduce

        .p2align 4
.Lloop4:
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rsi
        decq    %rcx
        jne     .Lloop4

.Lreduce:                                 /* fold ymm0 into a scalar in xmm0 */
        vextractf128 $1, %ymm0, %xmm1     /* xmm1 = high 2 lanes */
        vaddpd  %xmm1, %xmm0, %xmm0       /* xmm0 = [l0+l2, l1+l3] */
        vunpckhpd %xmm0, %xmm0, %xmm1     /* xmm1[63:0] = l1+l3 */
        vaddsd  %xmm1, %xmm0, %xmm0       /* xmm0[63:0] = full sum */

.Ltail1:                                  /* 0..3 remaining scalar elements */
        andq    $3, %rdi
        je      .Lsqrt

        .p2align 4
.Lloop1:
        vmovsd  (%rsi), %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0       /* scalar accumulate (safe now) */
        addq    $8, %rsi
        decq    %rdi
        jne     .Lloop1

.Lsqrt:
        vsqrtsd %xmm0, %xmm0, %xmm0       /* Euclidean norm */
        vzeroupper
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
