/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64: n = rdi, x = rsi, y = rdx, result in xmm0.
 * AVX (256-bit) vector accumulation over i = 0 .. (n & ~3)-1,
 * then a horizontal reduction and a scalar tail for the remaining
 * n % 4 elements.  Caller-saved registers only, no stack frame.
 */

    .text
    .globl dot
    .type dot, @function
dot:
    vxorpd  %ymm0, %ymm0, %ymm0          /* 4-lane accumulator = 0.0   */

    movq    %rdi, %rax
    andq    $-4, %rax                     /* rax = n & ~3 (vector limit) */
    xorl    %ecx, %ecx                    /* i = 0                       */
    testq   %rax, %rax
    je      .Lreduce                      /* n < 4: nothing vectorized   */

    .p2align 4
.Lvec:
    vmovupd (%rsi,%rcx,8), %ymm1          /* x[i..i+3] (unaligned)       */
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1   /* x[i..i+3] * y[i..i+3]       */
    vaddpd  %ymm1, %ymm0, %ymm0           /* accumulate                  */
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvec

.Lreduce:
    /* fold the four lanes of ymm0 into the low lane of xmm0 */
    vextractf128 $1, %ymm0, %xmm1         /* xmm1 = [x2, x3]             */
    vaddpd  %xmm1, %xmm0, %xmm0           /* [x0+x2, x1+x3]              */
    vpermilpd $1, %xmm0, %xmm1            /* swap the two doubles        */
    vaddsd  %xmm1, %xmm0, %xmm0           /* low lane = full sum         */

    /* scalar tail: i = n & ~3 .. n-1  (also handles all of n < 4) */
    cmpq    %rdi, %rcx
    jae     .Ldone
    .p2align 4
.Lscalar:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar

.Ldone:
    vzeroupper                            /* does not disturb xmm0       */
    ret

    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
