/* x86-64 assembly implementation of double dot(long n, const double *x, const double *y)
   Uses AVX2 for 4-way vectorization, scalar tail for remainder. */
.globl dot
dot:
    vxorpd %ymm0, %ymm0, %ymm0      /* accumulator = 0 (4 doubles) */
    movq   %rdi, %r8                /* r8 = n */
    andq   $-4, %r8                 /* r8 = n & ~3 (number of elements for vector loop) */
    xorl   %ecx, %ecx               /* i = 0 */
    testq  %r8, %r8
    jz     .Lscalar                /* skip vector loop if n < 4 */

.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1    /* x[i..i+3] */
    vmovupd (%rdx,%rcx,8), %ymm2    /* y[i..i+3] */
    vmulpd  %ymm1, %ymm2, %ymm1     /* multiply */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate */
    addq    $4, %rcx                /* i += 4 */
    cmpq    %r8, %rcx
    jl      .Lvector

.Lscalar:
    /* reduce ymm0 to a scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1   /* high 2 doubles */
    vaddpd %xmm1, %xmm0, %xmm0      /* low + high */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add: [sum0+sum1, sum1+sum0] */

    /* process the remaining (n % 4) elements */
    movq   %rdi, %r9
    andq   $3, %r9                  /* r9 = n & 3 */
    testq  %r9, %r9
    jz     .Ldone

    /* rcx already equals vector_end (r8) after vector loop */
.Lscalar_loop:
    movsd  (%rsi,%rcx,8), %xmm1     /* load x[i] */
    mulsd  (%rdx,%rcx,8), %xmm1     /* multiply by y[i] */
    addsd  %xmm1, %xmm0             /* accumulate */
    incq   %rcx
    decq   %r9
    jnz    .Lscalar_loop

.Ldone:
    vzeroupper
    ret
