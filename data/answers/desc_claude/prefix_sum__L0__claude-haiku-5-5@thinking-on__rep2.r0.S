/* void prefix_sum(long n, const long *a, long *out)
 *
 * SysV AMD64 ABI:
 *   rdi = n, rsi = a, rdx = out
 *
 * Uses SSE2 to process two 64-bit elements per iteration, with a scalar
 * tail for odd n. Only rax, rcx, rdi, rsi, rdx, r8, r9, xmm0-xmm2 are used.
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    xorl    %eax, %eax              /* i = 0                          */
    pxor    %xmm1, %xmm1            /* carry: both lanes = running s  */

    movq    %rdi, %rcx
    andq    $-2, %rcx               /* rcx = n rounded down to even   */
    jz      .Lafter_vec             /* n < 2: skip vector loop        */

.Lvec_loop:
    movdqu  (%rsi,%rax,8), %xmm0    /* xmm0 = [a[i], a[i+1]]          */
    movdqa  %xmm0, %xmm2
    pslldq  $8, %xmm2               /* xmm2 = [0, a[i]]               */
    paddq   %xmm2, %xmm0            /* xmm0 = [a[i], a[i]+a[i+1]]     */
    paddq   %xmm1, %xmm0            /* add carry from previous pairs  */
    movdqu  %xmm0, (%rdx,%rax,8)    /* store out[i], out[i+1]         */
    pshufd  $0xEE, %xmm0, %xmm1     /* broadcast lane 1 to both lanes */
    addq    $2, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop

.Lafter_vec:
    movq    %xmm1, %r8              /* r8 = running sum s (0 if none) */

    cmpq    %rdi, %rax
    jge     .Ldone

.Ltail_loop:                        /* at most one element remains    */
    movq    (%rsi,%rax,8), %r9
    addq    %r9, %r8
    movq    %r8, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail_loop

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
