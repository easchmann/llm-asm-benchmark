/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *      n   %rdi
 *      a   %xmm0
 *      x   %rsi
 *      y   %rdx
 *
 * Computes  y[i] = a * x[i] + y[i]  for i = 0 .. n-1.
 * n >= 1 is assumed, no overlap between x and y.
 * Only SSE2 / AVX / AVX2 instructions are used (no FMA, no AVX-512).
 * No calls to other functions.
 */

        .text
        .p2align 4
        .globl  axpy
        .type   axpy, @function
axpy:
        /* broadcast a to all 4 lanes of ymm2; xmm0 keeps the scalar a */
        vbroadcastsd    %xmm0, %ymm2

        xorl            %eax, %eax              /* i = 0               */
        movq            %rdi, %rcx
        shrq            $3, %rcx                /* rcx = n / 8         */
        je              .Lrest4                 /* n < 8               */

        .p2align 4
.Lloop8:
        /* 8 elements per iteration: two AVX2 chunks of 4 doubles */
        vmovupd         (%rsi,%rax,8), %ymm1
        vmulpd          %ymm2, %ymm1, %ymm1     /* a * x[i..i+3]       */
        vaddpd          (%rdx,%rax,8), %ymm1, %ymm1
        vmovupd         %ymm1, (%rdx,%rax,8)

        vmovupd         32(%rsi,%rax,8), %ymm3
        vmulpd          %ymm2, %ymm3, %ymm3     /* a * x[i+4..i+7]     */
        vaddpd          32(%rdx,%rax,8), %ymm3, %ymm3
        vmovupd         %ymm3, 32(%rdx,%rax,8)

        addq            $8, %rax
        decq            %rcx
        jne             .Lloop8

        /* remainder after the 8-wide loop is exactly (n & 7) */
.Lrest4:
        testq           $4, %rdi
        je              .Lrest2
        vmovupd         (%rsi,%rax,8), %ymm1
        vmulpd          %ymm2, %ymm1, %ymm1
        vaddpd          (%rdx,%rax,8), %ymm1, %ymm1
        vmovupd         %ymm1, (%rdx,%rax,8)
        addq            $4, %rax

.Lrest2:
        testq           $2, %rdi
        je              .Lrest1
        movsd           (%rsi,%rax,8), %xmm1
        mulsd           %xmm0, %xmm1
        addsd           (%rdx,%rax,8), %xmm1
        movsd           %xmm1, (%rdx,%rax,8)

        movsd           8(%rsi,%rax,8), %xmm1
        mulsd           %xmm0, %xmm1
        addsd           8(%rdx,%rax,8), %xmm1
        movsd           %xmm1, 8(%rdx,%rax,8)
        addq            $2, %rax

.Lrest1:
        testq           $1, %rdi
        je              .Ldone
        movsd           (%rsi,%rax,8), %xmm1
        mulsd           %xmm0, %xmm1
        addsd           (%rdx,%rax,8), %xmm1
        movsd           %xmm1, (%rdx,%rax,8)

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section        .note.GNU-stack,"",@progbits
