/* prefix_sum: out[i] = a[0] + ... + a[i]
 *   rdi = n, rsi = a, rdx = out
 *
 * SSE2 kernel: two 64-bit elements per iteration, with the running sum
 * carried in both lanes of %xmm1. A scalar step handles an odd trailing
 * element. Only SSE2 instructions are used, and nothing is called. */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    movq    %rdi, %rcx
    andq    $-2, %rcx           /* rcx = n rounded down to an even count */
    xorl    %eax, %eax          /* i = 0 */
    pxor    %xmm1, %xmm1        /* carry: running total in both 64-bit lanes */
    testq   %rcx, %rcx
    je      .Ltail

.Lloop:
    movdqu  (%rsi,%rax,8), %xmm0    /* xmm0 = [a_i, a_i+1]                 */
    movdqa  %xmm0, %xmm2
    pslldq  $8, %xmm2               /* xmm2 = [0, a_i]                     */
    paddq   %xmm2, %xmm0            /* xmm0 = [a_i, a_i + a_i+1]           */
    paddq   %xmm1, %xmm0            /* add running total from previous pair */
    movdqu  %xmm0, (%rdx,%rax,8)    /* store out[i], out[i+1]              */
    pshufd  $0xEE, %xmm0, %xmm1     /* broadcast high lane as new carry    */
    addq    $2, %rax
    cmpq    %rcx, %rax
    jb      .Lloop

.Ltail:
    cmpq    %rdi, %rax              /* any element left? (only when n is odd) */
    jae     .Ldone
    movq    %xmm1, %r9              /* running total so far                */
    addq    (%rsi,%rax,8), %r9
    movq    %r9, (%rdx,%rax,8)

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
