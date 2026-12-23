/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI: n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0.
 * Vectorized with AVX (4 doubles per iteration) plus a scalar epilogue.
 * No AVX-512, no external calls.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        /* %rdi = n, %rsi = x, %rdx = y */

        /* Vector accumulator: four running sums in %ymm1 */
        vxorpd  %ymm1, %ymm1, %ymm1

        /* Number of elements handled by the vector loop:
           %rcx = n - (n mod 4)  (floor down to a multiple of 4) */
        movq    %rdi, %rcx
        andq    $-4, %rcx
        xorl    %eax, %eax              /* i = 0 */
        testq   %rcx, %rcx
        je      .Ltail

.Lvec_loop:
        vmovupd (%rsi,%rax,8), %ymm0    /* ymm0 = x[i..i+3] */
        vmulpd  (%rdx,%rax,8), %ymm0, %ymm0   /* ymm0 = x[i..i+3] * y[i..i+3] */
        vaddpd  %ymm0, %ymm1, %ymm1     /* ymm1 += products */
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lvec_loop

.Ltail:
        /* Handle the remaining 0..3 elements one at a time.
           Products are accumulated into lane 0 of %ymm1; lanes 1..3
           still hold the partial sums from the vector loop. */
        cmpq    %rdi, %rax
        jae     .Lreduce
.Ltail_loop:
        vmovsd  (%rsi,%rax,8), %xmm0    /* xmm0 = x[i] */
        vmulsd  (%rdx,%rax,8), %xmm0, %xmm0   /* xmm0 = x[i] * y[i] */
        vaddsd  %xmm0, %xmm1, %xmm1     /* acc lane 0 += product */
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Ltail_loop

.Lreduce:
        /* Horizontal sum of the 4 lanes of %ymm1 */
        vextractf128 $1, %ymm1, %xmm2   /* xmm2 = (a2, a3) */
        vaddpd  %xmm2, %xmm1, %xmm1     /* xmm1 = (a0+a2, a1+a3) */
        vhaddpd %xmm1, %xmm1, %xmm0     /* xmm0 = (sum, sum) */
        vzeroupper
        ret

        .size   dot, .-dot
        .section .note.GNU-stack,"",@progbits
