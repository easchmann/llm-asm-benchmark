/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:  n -> rdi, x -> rsi, y -> rdx, result -> xmm0
 *
 *- 256-bit (AVX) vector loop over groups of 4 elements,
 *   then a scalar loop over the remaining (n mod 4) elements.
 *- Only caller-saved registers are touched, so nothing needs to be
 *   pushed/popped.
 *- The vector loop accumulates 4 partial sums in separate lanes, so the
 *   order of additions differs from a purely sequential sum; the low
 *   bits of the result can therefore differ by a few ULPs.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        movq    %rdi, %rax
        andq    $-4, %rax              /* rax = n & ~3 : end of vector part  */
        xorl    %ecx, %ecx             /* i = 0                              */
        vxorpd  %ymm0, %ymm0, %ymm0    /* 4-lane accumulator = 0.0           */

        .p2align 4
.Lvec:                                  /* for (; i + 4 <= n; i += 4)         */
        cmpq    %rax, %rcx
        jge     .Lreduce
        vmovupd (%rsi,%rcx,8), %ymm1    /* ymm1 = x[i .. i+3] (unaligned)    */
        vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1  /* *= y[i .. i+3]               */
        vaddpd  %ymm1, %ymm0, %ymm0     /* acc += ...                       */
        addq    $4, %rcx
        jmp     .Lvec

.Lreduce:                               /* horizontal sum of the 4 lanes     */
        vextractf128 $1, %ymm0, %xmm1   /* xmm1 = lanes 2..3                 */
        vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = [l0+l2, l1+l3]             */
        vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1[0] = xmm0[1]                 */
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0[0] = full sum so far         */

        .p2align 4
.Lscalar:                               /* remaining tail elements           */
        cmpq    %rdi, %rcx
        jge     .Ldone
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $1, %rcx
        jmp     .Lscalar

.Ldone:
        vzeroupper                      /* leaves the result in xmm0          */
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
