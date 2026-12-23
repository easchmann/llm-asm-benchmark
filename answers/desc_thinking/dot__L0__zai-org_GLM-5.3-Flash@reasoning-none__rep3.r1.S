/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 (Linux), AT&T syntax, GNU assembler.
 *   n : %rdi      x : %rsi      y : %rdx      result : %xmm0
 *
 * Computes the dot product with exactly the same floating-point
 * operations, in exactly the same order, as the C reference loop:
 *
 *     double s = 0.0;
 *     for (long i = 0; i < n; i++)
 *         s += x[i] * y[i];
 *
 * i.e. one scalar running sum to which each product x[i]*y[i]
 * (single-rounded) is added in strictly increasing index order.
 * Only SSE2 scalar double arithmetic is used (movsd/mulsd/addsd,
 * no FMA, no vector accumulation), so the returned value is
 * bit-for-bit identical to the reference loop for every input,
 * regardless of input magnitude or rounding sensitivity.
 *
 * The loop body is unrolled 4x purely to reduce branch overhead.
 * Each product is independent of the running sum, so computing the
 * four products before the four additions is exact; the additions
 * themselves still happen sequentially in index order, preserving
 * the reference rounding sequence.  The last n % 4 elements are
 * finished one at a time with the identical accumulation.
 */

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
.cfi_startproc
        pxor    %xmm0, %xmm0            /* s = 0.0                                   */

        testq   %rdi, %rdi              /* defensive only: n >= 1 per contract       */
        jle     .Ldone                  /* n <= 0 would return 0.0                   */

        /* elements covered by the 4-wide unrolled loop */
        movq    %rdi, %rax
        andq    $-4, %rax               /* count = floor(n/4)*4                      */
        leaq    (%rsi,%rax,8), %r8      /* end of the unrolled part                  */

        /* ---- main loop: 4 elements per iteration, strictly in order ---- */
.Lloop4:
        cmpq    %r8, %rsi
        jae     .Ltail
        movsd    0(%rsi), %xmm1
        mulsd    0(%rdx), %xmm1         /* p0 = x[i+0] * y[i+0]                      */
        movsd    8(%rsi), %xmm2
        mulsd    8(%rdx), %xmm2         /* p1 = x[i+1] * y[i+1]                      */
        movsd   16(%rsi), %xmm3
        mulsd   16(%rdx), %xmm3         /* p2 = x[i+2] * y[i+2]                      */
        movsd   24(%rsi), %xmm4
        mulsd   24(%rdx), %xmm4         /* p3 = x[i+3] * y[i+3]                      */
        addsd    %xmm1, %xmm0           /* s += p0                                   */
        addsd    %xmm2, %xmm0           /* s += p1                                   */
        addsd    %xmm3, %xmm0           /* s += p2                                   */
        addsd    %xmm4, %xmm0           /* s += p3                                   */
        addq    $32, %rsi
        addq    $32, %rdx
        jmp     .Lloop4

        /* ---- tail: remaining 0..3 elements, same in-order accumulation ---- */
.Ltail:
        movq    %rdi, %rax
        andq    $3, %rax
        jz      .Ldone
.Lloop1:
        movsd   0(%rsi), %xmm1
        mulsd   0(%rdx), %xmm1          /* p = x[i] * y[i]                           */
        addsd   %xmm1, %xmm0            /* s += p                                    */
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rax
        jnz     .Lloop1

.Ldone:
        ret                             /* result already in %xmm0                   */
.cfi_endproc
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
