    .text
    .globl  lower_bound
    .type   lower_bound, @function

/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)

   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

   Branchless binary search (monotone halving):

       base = 0; len = n;
       while (len > 1) {
           half  = len >> 1;
           base += (sorted[base+half-1] < key) ? half : 0;
           len  -= half;
       }
       base += (sorted[base] < key) ? 1 : 0;

   Invariant base + len <= n keeps every probe inside [0, n), so no
   index clamping is required.  The trip count depends only on n, so
   four keys can share one loop and overlap their probe loads.        */

lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp               /* scratch for 4 keys */

    movq    %rdx, %r9               /* queries remaining */
    xorq    %r10, %r10              /* query index */

    cmpq    $4, %r9
    jb      .Ltail_check

/* ===================== four keys at a time ===================== */
    .p2align 4
.Lquad:
    movq    (%rcx,%r10,8), %rax
    movq    %rax, (%rsp)
    movq    8(%rcx,%r10,8), %rax
    movq    %rax, 8(%rsp)
    movq    16(%rcx,%r10,8), %rax
    movq    %rax, 16(%rsp)
    movq    24(%rcx,%r10,8), %rax
    movq    %rax, 24(%rsp)

    xorl    %eax, %eax              /* base0 */
    xorl    %ebx, %ebx              /* base1 */
    xorl    %ebp, %ebp              /* base2 */
    xorl    %r11d, %r11d            /* base3 */

    movq    %rdi, %r12              /* len = n */
    cmpq    $1, %r12
    jbe     .Lquad_last

    .p2align 4
.Lquad_loop:
    movq    %r12, %r13
    shrq    $1, %r13                /* half = len >> 1 */

    leaq    (%rax,%r13), %r14
    movq    -8(%rsi,%r14,8), %r15
    cmpq    (%rsp), %r15
    cmovl   %r14, %rax

    leaq    (%rbx,%r13), %r14
    movq    -8(%rsi,%r14,8), %r15
    cmpq    8(%rsp), %r15
    cmovl   %r14, %rbx

    leaq    (%rbp,%r13), %r14
    movq    -8(%rsi,%r14,8), %r15
    cmpq    16(%rsp), %r15
    cmovl   %r14, %rbp

    leaq    (%r11,%r13), %r14
    movq    -8(%rsi,%r14,8), %r15
    cmpq    24(%rsp), %r15
    cmovl   %r14, %r11

    subq    %r13, %r12              /* len -= half */
    cmpq    $1, %r12
    ja      .Lquad_loop

.Lquad_last:
    leaq    1(%rax), %r14
    movq    (%rsi,%rax,8), %r15
    cmpq    (%rsp), %r15
    cmovl   %r14, %rax

    leaq    1(%rbx), %r14
    movq    (%rsi,%rbx,8), %r15
    cmpq    8(%rsp), %r15
    cmovl   %r14, %rbx

    leaq    1(%rbp), %r14
    movq    (%rsi,%rbp,8), %r15
    cmpq    16(%rsp), %r15
    cmovl   %r14, %rbp

    leaq    1(%r11), %r14
    movq    (%rsi,%r11,8), %r15
    cmpq    24(%rsp), %r15
    cmovl   %r14, %r11

    movq    %rax, (%r8,%r10,8)
    movq    %rbx, 8(%r8,%r10,8)
    movq    %rbp, 16(%r8,%r10,8)
    movq    %r11, 24(%r8,%r10,8)

    addq    $4, %r10
    subq    $4, %r9
    cmpq    $4, %r9
    jae     .Lquad

/* ======================= scalar remainder ====================== */
.Ltail_check:
    testq   %r9, %r9
    je      .Ldone

    .p2align 4
.Ltail:
    movq    (%rcx,%r10,8), %r13     /* key */
    xorl    %eax, %eax              /* base */
    movq    %rdi, %r12              /* len */
    cmpq    $1, %r12
    jbe     .Ltail_last

    .p2align 4
.Ltail_loop:
    movq    %r12, %rbx
    shrq    $1, %rbx
    leaq    (%rax,%rbx), %r14
    movq    -8(%rsi,%r14,8), %r15
    cmpq    %r13, %r15
    cmovl   %r14, %rax
    subq    %rbx, %r12
    cmpq    $1, %r12
    ja      .Ltail_loop

.Ltail_last:
    leaq    1(%rax), %r14
    movq    (%rsi,%rax,8), %r15
    cmpq    %r13, %r15
    cmovl   %r14, %rax

    movq    %rax, (%r8,%r10,8)
    addq    $1, %r10
    subq    $1, %r9
    jne     .Ltail

.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
