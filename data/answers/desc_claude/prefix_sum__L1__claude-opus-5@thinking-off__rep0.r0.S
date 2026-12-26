    .text
    .globl prefix_sum
    .type  prefix_sum, @function

/* void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 */
prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %eax, %eax          /* running sum s = 0 */
    xorl    %ecx, %ecx          /* index i = 0 */

    /* Vector part: process 4 elements per iteration using SSE2.
       Within a block of 4 [x0,x1,x2,x3] we compute the local prefix
       sums and add the broadcast running sum. */
    movq    %rdi, %r8
    andq    $-4, %r8            /* r8 = n & ~3 */
    jz      .Ltail

.Lvec:
    movdqu  (%rsi,%rcx,8), %xmm0        /* [x0, x1] */
    movdqu  16(%rsi,%rcx,8), %xmm1      /* [x2, x3] */

    /* local prefix within each pair */
    movdqa  %xmm0, %xmm2
    pslldq  $8, %xmm2                   /* [0, x0] */
    paddq   %xmm2, %xmm0                /* [x0, x0+x1] */

    movdqa  %xmm1, %xmm3
    pslldq  $8, %xmm3                   /* [0, x2] */
    paddq   %xmm3, %xmm1                /* [x2, x2+x3] */

    /* broadcast running sum s */
    movq    %rax, %xmm4
    pshufd  $0x44, %xmm4, %xmm4         /* [s, s] */

    paddq   %xmm4, %xmm0                /* [s+x0, s+x0+x1] */
    movdqu  %xmm0, (%rdx,%rcx,8)

    /* broadcast high lane of xmm0 (s + x0 + x1) */
    pshufd  $0xEE, %xmm0, %xmm5         /* [hi, hi] */
    paddq   %xmm5, %xmm1
    movdqu  %xmm1, 16(%rdx,%rcx,8)

    /* new running sum = high qword of xmm1 */
    pshufd  $0xEE, %xmm1, %xmm6
    movq    %xmm6, %rax

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec

.Ltail:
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
