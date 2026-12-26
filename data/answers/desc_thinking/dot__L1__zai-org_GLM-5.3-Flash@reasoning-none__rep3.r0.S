/*
 * double dot(long n, const double *x, const double *y)
 *
 * Computes s = sum_{i=0}^{n-1} x[i] * y[i], s starts at 0.
 *
 * System V AMD64 calling convention:
 *   %rdi = n, %rsi = x, %rdx = y, result returned in %xmm0.
 *
 * Strategy: AVX 256-bit main loop (8 doubles/iteration, two accumulators),
 * one AVX 4-double block, then scalar tail. No reads past the n elements.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        /* accumulators: ymm4/ymm5 (4 doubles each), xmm7 (scalar tail) */
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %xmm7, %xmm7, %xmm7

        /* ---------------- main loop: 8 doubles per iteration ------------- */
        movq    %rdi, %rax
        shrq    $3, %rax                /* number of full 8-double blocks */
        je      .Lafter_main

        .p2align 4
.Lmain_loop:
        vmovupd   (%rsi),  %ymm0        /* x[i .. i+3]   */
        vmovupd  32(%rsi),  %ymm1        /* x[i+4 .. i+7] */
        vmulpd    (%rdx),  %ymm0, %ymm0 /* x * y         */
        vmulpd  32(%rdx),  %ymm1, %ymm1
        vaddpd  %ymm0, %ymm4, %ymm4     /* acc0 += prod  */
        vaddpd  %ymm1, %ymm5, %ymm5     /* acc1 += prod  */
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $1,  %rax
        jne     .Lmain_loop

.Lafter_main:
        andq    $7, %rdi                /* remaining element count (0..7) */

        /* ---------------- one 4-double AVX block, if present -------------- */
        testq   $4, %rdi
        je      .Ltail
        vmovupd (%rsi), %ymm0
        vmulpd  (%rdx), %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        addq    $32, %rsi
        addq    $32, %rdx
        andq    $3, %rdi

        /* ---------------- scalar tail (up to 3 elements) ------------------- */
        .p2align 4
.Ltail:
        testq   %rdi, %rdi
        je      .Lreduce
.Ltail_loop:
        vmovsd  (%rsi), %xmm0
        vmulsd  (%rdx), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm7, %xmm7
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rdi
        jne     .Ltail_loop

        /* ---------------- horizontal reduction ----------------------------- */
.Lreduce:
        vaddpd       %ymm5, %ymm4, %ymm4  /* four partial sums in ymm4   */
        vextractf128 $1, %ymm4, %xmm0     /* upper two partial sums      */
        vaddpd       %xmm0, %xmm4, %xmm4  /* {a+e, b+d}                  */
        vunpckhpd    %xmm4, %xmm4, %xmm1  /* broadcast high lane         */
        vaddsd       %xmm1, %xmm4, %xmm0  /* (a+e) + (b+d)               */
        vaddsd       %xmm7, %xmm0, %xmm0  /* add scalar tail sum         */
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
