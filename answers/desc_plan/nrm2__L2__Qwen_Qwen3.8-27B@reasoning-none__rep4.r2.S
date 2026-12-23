/*
 * double nrm2(long n, const double *x)
 *
 * x86-64 Linux, System V calling convention
 * AT&T syntax, GNU assembler
 *
 * Uses AVX (256-bit) for vectorized accumulation of squares,
 * then scalar epilogue for the tail, then sqrt.
 */

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    /*
     * Entry:
     *   %rdi = n (long, >= 1)
     *   %rsi = pointer to x[0]
     */

    /*
     * Compute q = n / 4 and r = n % 4
     * %rax = q, %rbx = r
     */
    movq    %rdi, %rax            /* rax = n */
    movq    %rax, %rbx            /* rbx = n (for tail count later) */
    andq    $3, %rbx              /* rbx = r = n % 4 */
    shrq    $2, %rax              /* rax = q = n / 4 */

    /*
     * Initialize YMM0 (vector accumulator) to zero
     */
    vxorps  %ymm0, %ymm0, %ymm0

    /*
     * Set up pointer for vector loop
     * %r8 = current pointer into x for vector loads
     */
    movq    %rsi, %r8             /* r8 = x */

    /*
     * Vector loop: process q chunks of 4 doubles each
     */
    testq   %rax, %rax
    je      .Lvector_done

.Lvector_loop:
    vmovupd (%r8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $32, %r8              /* advance pointer by 4 doubles (32 bytes) */
    decq    %rax
    jne     .Lvector_loop

.Lvector_done:
    /*
     * Now handle the tail: rbx = r remaining elements starting at r8
     * (r8 points to the first tail element after vector loop)
     */

    /*
     * Reduce YMM0 to a scalar sum
     * YMM0 = [a, b, c, d]
     * We want a + b + c + d
     */

    /* Extract low and high 128-bit halves */
    vextractf128 $0, %ymm0, %xmm1   /* xmm1 = [a, b] */
    vextractf128 $1, %ymm0, %xmm2   /* xmm2 = [c, d] */

    /* Add corresponding elements: xmm3 = [a+c, b+d] */
    vaddpd  %xmm2, %xmm1, %xmm3

    /*
     * Now sum the two halves of xmm3: (a+c) + (b+d)
     * Permute xmm3 to swap halves: xmm4 = [b+d, a+c]
     * Add: xmm5 = [a+c+b+d, b+d+a+c]
     */
    vmovupd %xmm3, %xmm4
    vpermilpd $1, %xmm4, %xmm4       /* xmm4 = [b+d, a+c] */
    vaddpd  %xmm4, %xmm3, %xmm3      /* xmm3 = [a+c+b+d, a+c+b+d] */

    /*
     * Initialize scalar accumulator (xmm0) to zero, then add the reduced sum
     * The result of the reduction is in the low 64 bits of xmm3
     */
    vmovsd  %xmm3, %xmm0            /* move scalar sum to xmm0 */

    /*
     * Process tail elements (rbx = 0, 1, 2, or 3)
     * For each: load, square, add to xmm0
     */

    /* Tail element 0 */
    testq   %rbx, %rbx
    je      .Ltail_done
    vmovsd  (%r8), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0
    addq    $8, %r8
    decq    %rbx
    testq   %rbx, %rbx
    je      .Ltail_done

    /* Tail element 1 */
    vmovsd  (%r8), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0
    addq    $8, %r8
    decq    %rbx
    testq   %rbx, %rbx
    je      .Ltail_done

    /* Tail element 2 */
    vmovsd  (%r8), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0

.Ltail_done:
    /*
     * Take square root: result in xmm0
     */
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper

    ret

    .size nrm2, .-nrm2
