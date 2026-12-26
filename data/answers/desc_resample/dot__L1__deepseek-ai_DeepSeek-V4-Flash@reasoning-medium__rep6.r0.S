/* dot product of two double arrays using SSE2 */
    .text
    .globl dot
    .type dot, @function
dot:
    xorps %xmm0, %xmm0          /* sums = 0.0 */

    movq %rdi, %rcx            /* rcx = n */
    shrq $1, %rcx              /* number of 2-element chunks */
    test %rcx, %rcx
    je .L_remainder

.L_pairs:
    movupd (%rsi), %xmm1       /* load x[i:i+1] */
    movupd (%rdx), %xmm2       /* load y[i:i+1] */
    mulpd %xmm2, %xmm1         /* multiply element-wise */
    addpd %xmm1, %xmm0         /* accumulate pair sum */
    addq $16, %rsi
    addq $16, %rdx
    decq %rcx
    jnz .L_pairs

.L_remainder:
    movq %rdi, %rcx
    andq $1, %rcx              /* n mod 2 */
    test %rcx, %rcx
    je .L_done

    movsd (%rsi), %xmm1        /* load scalar x[n-1] */
    movsd (%rdx), %xmm2        /* load scalar y[n-1] */
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

.L_done:
    /* horizontal add: sum of the two doubles in xmm0 */
    movhlps %xmm0, %xmm1       /* move high quad to low */
    addsd %xmm1, %xmm0         /* add low + high */
    ret

    .size dot, .-dot
