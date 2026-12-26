/*
 * double dot(long n, const double *x, const double *y)
 *
 * Computes the dot product of two double-precision vectors x and y of length n.
 *
 * System V AMD64 ABI calling convention:
 *   RDI = n (long)
 *   RSI = x (const double *)
 *   RDX = y (const double *)
 *   Return value in XMM0.
 *
 * Strategy:
 *   - Use AVX2 256-bit loads (4 doubles per iteration) when available.
 *   - Process remainder with SSE2 128-bit loads (2 doubles) and scalar.
 *   - Horizontal reduction at the end.
 */
.section .text
.global dot
.type dot, @function
dot:
    /* Arguments: RDI=n, RSI=x, RDX=y */
    testq   %rdi, %rdi
    jle     .Lreturn_zero       /* n <= 0 (should not happen per spec, but safe) */

    vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = sum4 (4 doubles) */
    vxorpd  %ymm1, %ymm1, %ymm1     /* ymm1 = sum4_2 for unrolling */
    vxorpd  %xmm2, %xmm2, %xmm2     /* xmm2 = sum2 (2 doubles) for remainder */

    movq    %rdi, %rcx              /* rcx = n */
    shrq    $4, %rcx                /* rcx = n / 4 (number of 4-element chunks) */
    je      .Lremainder_4           /* if n < 4, skip vector loop */

    /* Align pointers for possible aligned loads (not required for correctness) */
    /* Main loop: process 8 elements per iteration (2 x 256-bit loads) for ILP */
.Lvector_loop:
    vmovupd (%rsi), %ymm3           /* load 4 doubles from x */
    vmovupd (%rdx), %ymm4           /* load 4 doubles from y */
    vmulpd  %ymm4, %ymm3, %ymm3     /* x * y */
    vaddpd  %ymm3, %ymm0, %ymm0     /* accumulate into sum4 */

    vmovupd 32(%rsi), %ymm3         /* next 4 doubles from x */
    vmovupd 32(%rdx), %ymm4         /* next 4 doubles from y */
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1     /* accumulate into sum4_2 */

    addq    $64, %rsi               /* advance x by 8 doubles (64 bytes) */
    addq    $64, %rdx               /* advance y by 8 doubles */
    decq    %rcx
    jne     .Lvector_loop

    /* Combine the two accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0

    /* Remaining elements after 8-element chunks: n % 8 */
    movq    %rdi, %rcx
    andq    $7, %rcx                /* rcx = n % 8 */
    je      .Lhorizontal_reduce

    cmpq    $4, %rcx
    jl      .Lremainder_sse2        /* 1,2,3 elements left -> handle with SSE2/scalar */

    /* Exactly 4 elements left (rcx == 4) */
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    jmp     .Lhorizontal_reduce

.Lremainder_sse2:
    /* Handle 1, 2, or 3 elements using 128-bit loads */
    testb   $2, %cl                 /* check bit 1 (2 elements) */
    je      .Lremainder_scalar

    /* 2 or 3 elements: load 2 doubles */
    vmovupd (%rsi), %xmm1
    vmovupd (%rdx), %xmm3
    vmulpd  %xmm3, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2     /* xmm2 holds sum of first 2 products */
    addq    $16, %rsi
    addq    $16, %rdx

.Lremainder_scalar:
    testb   $1, %cl                 /* check bit 0 (1 element) */
    je      .Ladd_xmm2

    /* 1 element left (or 3rd element) */
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2     /* accumulate into low qword of xmm2 */

.Ladd_xmm2:
    /* Add xmm2 (2 doubles) to ymm0 */
    vinsertf128 $1, %xmm2, %ymm0, %ymm0   /* merge xmm2 into high lane of ymm0 */
    /* Now ymm0 has 4 partial sums; fall through to horizontal reduction */

.Lhorizontal_reduce:
    /* Horizontal sum of 4 doubles in ymm0 -> scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1         /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0           /* add high to low */
    vhaddpd %xmm0, %xmm0, %xmm0           /* horizontal add within 128-bit */
    vmovsd  %xmm0, %xmm0                  /* result in xmm0 (low qword) */
    ret

.Lremainder_4:
    /* n < 4: handle with SSE2/scalar directly */
    movq    %rdi, %rcx
    vxorpd  %xmm0, %xmm0, %xmm0           /* xmm0 = sum (2 doubles) */
    vxorpd  %xmm1, %xmm1, %xmm1

    testb   $2, %cl
    je      .Lrem4_scalar

    /* 2 or 3 elements */
    vmovupd (%rsi), %xmm2
    vmovupd (%rdx), %xmm3
    vmulpd  %xmm3, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    addq    $16, %rsi
    addq    $16, %rdx

.Lrem4_scalar:
    testb   $1, %cl
    je      .Lhadd_xmm0

    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

.Lhadd_xmm0:
    vhaddpd %xmm0, %xmm0, %xmm0
    ret

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
