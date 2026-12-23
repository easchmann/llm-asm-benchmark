/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.
 * Vectorised (AVX, 256-bit, 4 doubles per iteration) with a scalar tail.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        /* rax = n & -3? no: round n down to a multiple of 4 -> vector limit */
        movq    %rdi, %rax
        andq    $-4, %rax               /* number of elements handled vectorially */

        xorq    %rcx, %rcx              /* i = 0 */
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc = 0.0 (4 lanes) */

        testq   %rax, %rax
        jz      .Lreduce

        .p2align 4
.Lvec:
        /* acc += x[i..i+3] * y[i..i+3] */
        vmovupd (%rsi,%rcx,8), %ymm1
        vmovupd (%rdx,%rcx,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jl      .Lvec

.Lreduce:
        /* horizontal reduction of ymm0 into the low lane of xmm0 */
        vextractf128 $1, %ymm0, %xmm1   /* xmm1 = high 128 bits of acc */
        vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = 2 partial sums */
        vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1 = [hi, hi] */
        vaddsd  %xmm1, %xmm0, %xmm0     /* sum in xmm0[0] */

        .p2align 4
.Lscalar:
        /* tail: i = n mod 4 remaining elements */
        cmpq    %rdi, %rcx
        jge     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rcx
        jmp     .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
