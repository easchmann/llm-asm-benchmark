/* prefix_sum: void prefix_sum(long n, const long *a, long *out) */
    .text
    .globl prefix_sum
prefix_sum:
    xorl %r10d, %r10d          /* s = 0 */
    movq %rdi, %rcx
    shrq $1, %rcx              /* blocks = n / 2 */
    testq %rcx, %rcx
    jz   .L_tail

.L_loop:
    movdqu (%rsi), %xmm0       /* load a[i], a[i+1] */
    movdqa %xmm0, %xmm1
    pslldq $8, %xmm1           /* xmm1 = (0, a[i]) */
    paddq  %xmm0, %xmm1        /* xmm1 = (a[i], a[i]+a[i+1]) */

    movq   %r10, %xmm2
    punpcklqdq %xmm2, %xmm2    /* xmm2 = (s, s) */
    paddq  %xmm2, %xmm1        /* xmm1 = (s+a[i], s+a[i]+a[i+1]) */

    movdqu %xmm1, (%rdx)       /* store two results */

    movdqa %xmm1, %xmm3
    pshufd $0xee, %xmm3, %xmm3 /* xmm3 = (high, high) */
    movq   %xmm3, %r10         /* s = high element */

    addq   $16, %rsi
    addq   $16, %rdx
    decq   %rcx
    jnz    .L_loop

.L_tail:
    testq  $1, %rdi
    jz     .L_done
    movq   (%rsi), %rax
    addq   %rax, %r10
    movq   %r10, (%rdx)

.L_done:
    ret
