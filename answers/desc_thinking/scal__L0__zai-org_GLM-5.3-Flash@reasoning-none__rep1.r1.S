/*
 * scal.S — void scal(long n, double a, double *x)
 *
 * Computes  x[i] = a * x[i]  for i = 0 .. n-1, updating x in place.
 * Every element is multiplied by a exactly once (IEEE-correct even
 * for infinities / NaNs).
 *
 * System V AMD64 (Linux) arguments:
 *   n  -> rdi
 *   a  -> xmm0 (double)
 *   x  -> rsi
 *
 * Vectorization strategy (AVX + AVX2 broadcast, no AVX-512):
 *   1. broadcast a into ymm0 = {a, a, a, a}
 *   2. main loop: 8 doubles per iteration (2 x vmulpd)
 *   3. one extra 4-wide block when (n % 8) >= 4
 *   4. scalar (vmulsd) tail for the remaining 0..3 elements
 * Unaligned vmovupd is used, so no alignment assumptions are made.
 * n is handled exactly at runtime; the vector loop is skipped when
 * n < 8 and the tail loop when the remainder is 0.
 */
        .text
        .p2align 4
        .globl scal
        .type scal, @function
scal:
        /* ymm0 = {a, a, a, a}; low 64 bits of xmm0 still hold a */
        vbroadcastsd %xmm0, %ymm0

        /*
         * Main vector loop: 8 doubles per iteration.
         * rcx = n rounded down to a multiple of 8 (loop end count)
         * rdx = number of elements processed so far
         */
        movq    %rdi, %rcx
        andq    $-8, %rcx
        xorl    %edx, %edx
.Lloop8:
        vmovupd (%rsi,%rdx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi,%rdx,8)

        vmovupd 32(%rsi,%rdx,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, 32(%rsi,%rdx,8)

        addq    $8, %rdx
        cmpq    %rcx, %rdx
        jne     .Lloop8

        /*
         * Possibly one more 4-double vector block.
         * rax = remaining elements = n - (n & ~7), which is in 0..7.
         */
        movq    %rdi, %rax
        subq    %rdx, %rax
        cmpq    $4, %rax
        jb      .Ltail

        vmovupd (%rsi,%rdx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi,%rdx,8)
        addq    $4, %rdx
        subq    $4, %rax

        /*
         * Scalar tail: up to 3 remaining elements.
         * xmm0 still contains a in its low lane.
         */
.Ltail:
        testq   %rax, %rax
        jz      .Ldone
.Ltailloop:
        vmulsd  (%rsi,%rdx,8), %xmm0, %xmm1
        vmovsd  %xmm1, (%rsi,%rdx,8)
        incq    %rdx
        decq    %rax
        jne     .Ltailloop

.Ldone:
        vzeroupper
        ret

        .size scal, .-scal

        .section .note.GNU-stack,"",@progbits
