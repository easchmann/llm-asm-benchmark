/* prefix_sum: void prefix_sum(long n, const long *a, long *out) */
    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xorl    %eax, %eax          /* s = 0 */
    movq    %rdi, %rcx          /* rcx = n (remaining count) */

    /* Process 2 elements at a time with SSE2 */
    cmpq    $2, %rcx
    jl      1f                  /* if n < 2, go to scalar loop */

2:  /* main loop: handle 2 elements */
    movdqu  (%rsi), %xmm0       /* load a[i], a[i+1] */
    movdqa  %xmm0, %xmm1        /* copy */
    psrldq  $8, %xmm0, %xmm1    /* xmm1 = [0, a[i]] */
    paddq   %xmm1, %xmm0        /* xmm0 = [a[i], a[i]+a[i+1]] */

    /* broadcast previous sum s to both lanes */
    movq    %rax, %xmm2         /* xmm2 = s (low 64-bit) */
    punpcklqdq %xmm2, %xmm2     /* xmm2 = [s, s] */
    paddq   %xmm2, %xmm0        /* add previous sum to both elements */

    movdqu  %xmm0, (%rdx)       /* store out[i], out[i+1] */

    /* extract new s = high element of xmm0 */
    movdqa  %xmm0, %xmm3
    psrldq  $8, %xmm3           /* move high qword to low */
    movq    %xmm3, %rax         /* s = out[i+1] */

    addq    $16, %rsi           /* advance a by 2 longs */
    addq    $16, %rdx           /* advance out by 2 longs */
    subq    $2, %rcx
    cmpq    $2, %rcx
    jge     2b

1:  /* handle remaining 1 element if any */
    testq   %rcx, %rcx
    jz      3f
    movq    (%rsi), %r8         /* load a[i] */
    addq    %rax, %r8           /* add previous sum */
    movq    %r8, (%rdx)         /* store out[i] */

3:
    ret
    .size   prefix_sum, .-prefix_sum
