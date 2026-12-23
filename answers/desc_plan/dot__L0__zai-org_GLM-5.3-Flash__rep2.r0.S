/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 * n  -> RDI, x -> RSI, y -> RDX, return value -> XMM0.
 *
 * Vector main loop processes 4 doubles per pass with AVX (256-bit).
 * The remainder (n & 3) is handled strictly scalar, so no bytes beyond
 * x[n-1] / y[n-1] are ever touched. FMA is not used (not assumed to be
 * available); separate mul/add preserve IEEE double rounding, matching
 * the reference C loop.
 */
    .text
    .globl dot
    .type dot, @function

dot:
    /* YMM0 = vector accumulator, initialized to all-zero doubles */
    vxorpd %ymm0, %ymm0, %ymm0

    /* rax = n; edi = r = n & 3 (scalar remainder count); rax = q = n / 4 */
    movq  %rdi, %rax
    andl  $3, %edi
    shrq  $2, %rax
    movq  %rax, %rcx              /* rcx = q: loop counter for vector loop */
    testq %rax, %rax
    je    .Lreduce                /* q == 0 (n < 4): skip vector loop */

.Lvec_loop:
    vmovupd (%rsi), %ymm1         /* 4 doubles of x (unaligned load) */
    vmovupd (%rdx), %ymm2         /* 4 doubles of y (unaligned load) */
    vmulpd  %ymm2, %ymm1, %ymm1   /* products                       */
    vaddpd  %ymm1, %ymm0, %ymm0   /* accumulate into YMM0           */
    addq    $32, %rsi             /* advance x by 4 doubles         */
    addq    $32, %rdx             /* advance y by 4 doubles         */
    decq    %rcx
    jnz     .Lvec_loop

    /*
     * Reduce the four double lanes of YMM0 into XMM0.
     * If q == 0 all lanes are zero, so this is still correct and
     * simply leaves 0.0 in XMM0.
     */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1 /* xmm1 = lanes 2,3             */
    vaddpd  %xmm1, %xmm0, %xmm0   /* xmm0 = [a0+a2, a1+a3]        */
    vhaddpd %xmm0, %xmm0, %xmm0   /* low lane = (a0+a2)+(a1+a3)   */

    /* Scalar remainder loop: r = n & 3 iterations (0 <= r <= 3). */
    testl %edi, %edi
    je    .Ldone

.Lscalar_loop:
    movsd (%rsi), %xmm1           /* x[i] */
    mulsd (%rdx), %xmm1           /* x[i] * y[i] */
    addsd %xmm1, %xmm0            /* s += product */
    addq  $8, %rsi
    addq  $8, %rdx
    decl  %edi
    jnz   .Lscalar_loop

.Ldone:
    vzeroupper                    /* clear upper YMM halves before returning */
    ret

    .size dot, .-dot
