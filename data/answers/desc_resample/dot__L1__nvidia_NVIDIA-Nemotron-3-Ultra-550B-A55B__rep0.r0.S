.text
.globl dot
.type dot, @function
dot:
    /* 
     * double dot(long n, const double *x, const double *y)
     * 
     * System V AMD64 ABI:
     *   rdi = n
     *   rsi = x
     *   rdx = y
     *   Return value in xmm0
     */

    /* Zero the AVX accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Vector loop: process 4 doubles per iteration (256-bit = 4*64) */
    movq    %rdi, %rcx           /* copy n */
    shrq    $2, %rcx             /* rcx = n / 4 */
    testq   %rcx, %rcx
    je      .Lremainder          /* if n < 4, skip vector loop */

.Lvector_loop:
    vmovupd (%rsi), %ymm1        /* load 4 doubles from x */
    vmovupd (%rdx), %ymm2        /* load 4 doubles from y */
    vmulpd  %ymm2, %ymm1, %ymm1  /* ymm1 = x * y */
    vaddpd  %ymm1, %ymm0, %ymm0  /* accumulate */
    addq    $32, %rsi            /* advance pointers by 4*8 bytes */
    addq    $32, %rdx
    decq    %rcx
    jne     .Lvector_loop

.Lremainder:
    /* Handle remaining 0-3 elements */
    andq    $3, %rdi             /* rdi = n % 4 */
    testq   %rdi, %rdi
    je      .Lreduce

    /* Scalar accumulator for remainder */
    vxorpd  %xmm3, %xmm3, %xmm3

.Lremainder_loop:
    vmovsd  (%rsi), %xmm1        /* load x[i] */
    vmovsd  (%rdx), %xmm2        /* load y[i] */
    vmulsd  %xmm2, %xmm1, %xmm1  /* multiply */
    vaddsd  %xmm1, %xmm3, %xmm3  /* accumulate */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lremainder_loop

.Lreduce:
    /* Reduce ymm0 (4 partial sums) to a single double in xmm0 */
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits -> xmm1 */
    vaddpd       %xmm1, %xmm0, %xmm0 /* add high to low */
    vhaddpd      %xmm0, %xmm0, %xmm0 /* horizontal add: xmm0[0] += xmm0[1] */

    /* Add remainder sum (if any) */
    vaddsd  %xmm3, %xmm0, %xmm0

    /* Clean up upper YMM state for ABI compliance */
    vzeroupper

    ret
.size dot, .-dot
