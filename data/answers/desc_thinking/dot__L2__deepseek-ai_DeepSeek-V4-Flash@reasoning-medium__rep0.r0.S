/* dot product of two double arrays.
   long n in %rdi, const double *x in %rsi, const double *y in %rdx
   returns double in %xmm0 */
    .text
    .globl  dot
dot:
    /* Save n and compute count = n & ~3, remainder = n - count */
    movq    %rdi, %r8          /* r8 = n */
    movq    %r8, %rcx
    andq    $-4, %rcx          /* rcx = count (multiple of 4) */
    subq    %rcx, %r8          /* r8 = remainder */

    /* Zero the vector accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0

    xorl    %eax, %eax         /* i = 0 */
    testq   %rcx, %rcx
    jz      after_vec          /* if count == 0, skip vector loop */

vec_loop:
    vmovupd (%rsi,%rax,8), %ymm1   /* load 4 doubles from x[i..i+3] */
    vmovupd (%rdx,%rax,8), %ymm2   /* load 4 doubles from y[i..i+3] */
    vmulpd  %ymm2, %ymm1, %ymm1    /* elementwise product */
    vaddpd  %ymm1, %ymm0, %ymm0    /* accumulate */
    addq    $4, %rax
    cmpq    %rax, %rcx
    jne     vec_loop

after_vec:
    /* Horizontal add the four doubles in %ymm0 into a scalar in %xmm0 */
    vextractf128 $1, %ymm0, %xmm1  /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0    /* add low and high pairs → (a0+a2, a1+a3) */
    vunpckhpd %xmm0, %xmm0, %xmm1  /* duplicate second element */
    vaddsd  %xmm1, %xmm0, %xmm0    /* add the two -> scalar sum of 4 elements */

    /* Scalar tail (remainder) */
    movq    %r8, %r9          /* r9 = remainder */
    testq   %r9, %r9
    jz      done

rem_loop:
    vmovsd  (%rsi,%rax,8), %xmm1   /* load x[i] */
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1  /* x[i] * y[i] */
    vaddsd  %xmm1, %xmm0, %xmm0    /* add to result */
    incq    %rax
    decq    %r9
    jnz     rem_loop

done:
    vzeroupper                /* clean up upper YMM state */
    ret
