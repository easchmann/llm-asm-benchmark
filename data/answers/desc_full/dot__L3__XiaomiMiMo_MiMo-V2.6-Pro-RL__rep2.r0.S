/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI:
 *      rdi = n   (number of elements, at least 1)
 *      rsi = x   (pointer to n doubles)
 *      rdx = y   (pointer to n doubles)
 *      returns sum_i x[i]*y[i] in xmm0
 *
 * Implementation: AVX/AVX2 vector loop (4 doubles per ymm register) with
 * 4 independent accumulators, 16 elements per iteration, a 4-element tail
 * loop and a scalar tail loop.  All loads are unaligned (vmovupd) and are
 * always fully inside the arrays, so no over-reads happen.
 * No function calls; no callee-saved registers are touched.
 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        vpxor   %ymm0, %ymm0, %ymm0         /* accumulator 0 */
        vpxor   %ymm1, %ymm1, %ymm1         /* accumulator 1 */
        vpxor   %ymm2, %ymm2, %ymm2         /* accumulator 2 */
        vpxor   %ymm3, %ymm3, %ymm3         /* accumulator 3 */
        vpxor   %xmm8, %xmm8, %xmm8         /* scalar tail accumulator */

        movq    %rdi, %rcx                  /* rcx = elements left */

/* ---- 16 elements per iteration ------------------------------------ */
.Lblk16:
        cmpq    $16, %rcx
        jb      .Lblk4

        vmovupd 0(%rsi), %ymm4
        vmulpd  0(%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi), %ymm5
        vmulpd  32(%rdx), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1

        vmovupd 64(%rsi), %ymm6
        vmulpd  64(%rdx), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmovupd 96(%rsi), %ymm7
        vmulpd  96(%rdx), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rcx
        cmpq    $16, %rcx
        jae     .Lblk16

/* ---- 4 elements per iteration ------------------------------------- */
.Lblk4:
        cmpq    $4, %rcx
        jb      .Ltail

        vmovupd 0(%rsi), %ymm4
        vmulpd  0(%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lblk4

/* ---- scalar tail (0..3 elements) ---------------------------------- */
.Ltail:
        testq   %rcx, %rcx
        jz      .Lreduce

.Ltailloop:
        vmovsd  (%rsi), %xmm9
        vmulsd  (%rdx), %xmm9, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rcx
        jnz     .Ltailloop

/* ---- final reduction: everything ends up in xmm0 ------------------ */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0         /* acc = [a0 a1 a2 a3] */

        vextractf128 $1, %ymm0, %xmm1       /* xmm1 = [a2 a3]       */
        vaddpd  %xmm1, %xmm0, %xmm0         /* xmm0 = [a0+a2 a1+a3] */
        vpermilpd $1, %xmm0, %xmm1          /* xmm1 = [a1+a3 a0+a2] */
        vaddsd  %xmm1, %xmm0, %xmm0         /* xmm0[0] = sum        */

        vaddsd  %xmm8, %xmm0, %xmm0         /* add scalar tail sum  */
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
