/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.
 * AVX (256-bit) vector part (4 doubles per step) + scalar tail.
 */

        .text
        .globl  dot
        .type   dot, @function
dot:
        xorl    %ecx, %ecx              /* i = 0                              */
        movq    %rdi, %rax
        andq    $-4, %rax               /* limit = n & ~3 (multiple of 4)     */
        vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulators = 0.0          */

        cmpq    %rax, %rcx
        jae     .Lreduce                /* n < 4: skip vector loop            */

        .p2align 4
.Lvec:
        vmovupd (%rsi,%rcx,8), %ymm1    /* x[i..i+3]                          */
        vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1   /* *= y[i..i+3]                */
        vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate 4 partial sums          */
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvec

.Lreduce:
        vextractf128 $1, %ymm0, %xmm1   /* xmm1 = upper 128 bits of ymm0      */
        vaddpd  %xmm1, %xmm0, %xmm0     /* 4 lanes -> 2 lanes                 */
        vpermilpd $1, %xmm0, %xmm1      /* swap the two doubles               */
        vaddsd  %xmm1, %xmm0, %xmm0     /* 2 lanes -> 1 lane in xmm0[0]       */

        .p2align 4
.Lscalar:                               /* tail: i = n & 3 elements           */
        cmpq    %rdi, %rcx
        jae     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $1, %rcx
        jmp     .Lscalar

.Ldone:
        vzeroupper                      /* result stays in xmm0               */
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
