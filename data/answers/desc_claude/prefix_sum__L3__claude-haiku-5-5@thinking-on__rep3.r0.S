/* prefix_sum: out[i] = a[0] + a[1] + ... + a[i]
 *
 * void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * Processes two 64-bit elements per iteration with SSE2, then handles
 * an odd trailing element with scalar code.
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    xorl    %ecx, %ecx              /* i = 0                                  */
    pxor    %xmm1, %xmm1            /* carry: running total in both lanes     */

    movq    %rdi, %r9
    andq    $-2, %r9                /* r9 = n rounded down to a multiple of 2 */
    cmpq    %r9, %rcx
    jae     .Ltail

.Lvec:
    movdqu  (%rsi,%rcx,8), %xmm0    /* xmm0 = [a[i], a[i+1]]                  */
    movdqa  %xmm0, %xmm2
    pslldq  $8, %xmm2               /* xmm2 = [0, a[i]]                       */
    paddq   %xmm2, %xmm0            /* xmm0 = [a[i], a[i] + a[i+1]]           */
    paddq   %xmm1, %xmm0            /* add carry to both lanes                */
    movdqu  %xmm0, (%rdx,%rcx,8)    /* store out[i], out[i+1]                 */
    pshufd  $0xEE, %xmm0, %xmm1     /* broadcast high qword as new carry      */
    addq    $2, %rcx
    cmpq    %r9, %rcx
    jb      .Lvec

.Ltail:
    movq    %xmm1, %rax             /* rax = running total so far             */
    cmpq    %rdi, %rcx
    jae     .Ldone

.Lscalar:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
