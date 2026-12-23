/* call-id: 438192 */
/*
 * dot.S -- double dot(long n, const double *x, const double *y)
 *
 * x86-64 Linux, System V AMD64 ABI, GNU assembler (AT&T syntax).
 *   %rdi = n (n >= 1), %rsi = x, %rdx = y; result returned in %xmm0.
 *
 * Only AVX (VEX, 128/256-bit) instructions plus one SSE2-class scalar
 * sequence encoded in VEX form. No AVX-512, no calls, no stack access,
 * only caller-saved registers.
 *
 * Strategy:
 *   1. main loop : 16 doubles/iteration with 4 independent YMM
 *                  accumulators; loads are unaligned-safe (vmovupd) and
 *                  never read past element n (loop count is masked).
 *   2. leftovers : one 8-double chunk (2 YMM blocks) and one 4-double
 *                  chunk (1 YMM block), according to the low bits of n.
 *   3. remainder : 0..3 doubles handled one at a time, scalar.
 *   4. epilogue  : horizontal reduction into a single double in %xmm0.
 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        /* ---- clear the accumulators ---------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc A */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc B */
        vxorpd  %ymm2, %ymm2, %ymm2     /* acc C */
        vxorpd  %ymm3, %ymm3, %ymm3     /* acc D */
        vxorpd  %xmm7, %xmm7, %xmm7     /* scalar accumulator (tail) */

        movq    %rdi, %rax              /* %rax = n, low bits used later */

        /* ---- main loop: 16 doubles per iteration ---------------------- */
        movq    %rax, %rcx
        andq    $-16, %rcx              /* %rcx = n & ~15 */
        jz      .Lskip16
        .p2align 4
.Lloop16:
        vmovupd (%rsi), %ymm8
        vmulpd  (%rdx), %ymm8, %ymm8    /* x-block * y-block */
        vaddpd  %ymm8, %ymm0, %ymm0     /* accA += products */

        vmovupd 32(%rsi), %ymm9
        vmulpd  32(%rdx), %ymm9, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1     /* accB += products */

        vmovupd 64(%rsi), %ymm10
        vmulpd  64(%rdx), %ymm10, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2    /* accC += products */

        vmovupd 96(%rsi), %ymm11
        vmulpd  96(%rdx), %ymm11, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3    /* accD += products */

        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %rcx
        jne     .Lloop16
.Lskip16:

        /* ---- leftover chunk of 8 doubles ------------------------------ */
        testb   $8, %al
        jz      .Lskip8
        vmovupd (%rsi), %ymm5
        vmulpd  (%rdx), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%rsi), %ymm6
        vmulpd  32(%rdx), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx
.Lskip8:

        /* ---- leftover chunk of 4 doubles ------------------------------ */
        testb   $4, %al
        jz      .Lskip4
        vmovupd (%rsi), %ymm6
        vmulpd  (%rdx), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        addq    $32, %rsi
        addq    $32, %rdx
.Lskip4:

        /* ---- remaining 0..3 doubles, element by element ---------------- */
        movq    %rax, %rcx
        andq    $3, %rcx                /* %rcx = n & 3 */
        jz      .Lreduce
.Llooptail:
        vmovsd  (%rsi), %xmm6           /* x[i] */
        vmulsd  (%rdx), %xmm6, %xmm6    /* x[i] * y[i] */
        vaddsd  %xmm6, %xmm7, %xmm7     /* scalar acc += product */
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rcx
        jne     .Llooptail

        /* ---- horizontal reduction of the accumulators ------------------ */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0     /* accA += accB */
        vaddpd  %ymm3, %ymm2, %ymm2     /* accC += accD */
        vaddpd  %ymm2, %ymm0, %ymm0     /* 4 partial sums in %ymm0 */
        vextractf128 $1, %ymm0, %xmm2   /* high 128 bits -> %xmm2 */
        vaddpd  %xmm2, %xmm0, %xmm0     /* pair the partial sums */
        vunpckhpd %xmm0, %xmm0, %xmm2   /* %xmm2 = high double of %xmm0 */
        vaddsd  %xmm2, %xmm0, %xmm0     /* final total */
        vaddsd  %xmm7, %xmm0, %xmm0     /* add scalar tail contribution */
        vzeroupper
        ret

        .size   dot, .-dot

        /* mark stack as non-executable */
        .section .note.GNU-stack,"",@progbits
