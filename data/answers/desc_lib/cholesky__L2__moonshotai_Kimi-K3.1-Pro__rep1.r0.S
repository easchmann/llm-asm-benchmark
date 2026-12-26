    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* n */
    movq    %rsi, %r13              /* A */
    leaq    (,%rdi,8), %r14         /* row size in bytes */
    xorl    %r15d, %r15d            /* i = 0 */
    movq    %r13, %rbx              /* address of row i */

.Lrow_loop:
    xorl    %ebp, %ebp              /* j = 0 */
    movq    %r13, %r9               /* address of row j */

.Lcolumn_loop:
    /* xmm0 = A[i,j], followed by subtraction of the dot product
       of the first j entries of rows i and j. */
    movsd   (%rbx,%rbp,8), %xmm0
    testq   %rbp, %rbp
    je      .Ldot_done

    movq    %rbx, %rcx
    movq    %r9, %rdx
    xorl    %r8d, %r8d              /* k = 0 */

.Ldot_loop:
    movsd   (%rcx), %xmm1
    mulsd   (%rdx), %xmm1
    subsd   %xmm1, %xmm0
    addq    $8, %rcx
    addq    $8, %rdx
    incq    %r8
    cmpq    %rbp, %r8
    jb      .Ldot_loop

.Ldot_done:
    cmpq    %r15, %rbp
    je      .Ldiagonal

    /* Off-diagonal entry: L[i,j] = xmm0 / L[j,j]. */
    divsd   (%r9,%rbp,8), %xmm0
    movsd   %xmm0, (%rbx,%rbp,8)

    incq    %rbp
    addq    %r14, %r9
    jmp     .Lcolumn_loop

.Ldiagonal:
    /* Fail also on NaN, zero, and negative pivots. */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lnot_positive_definite

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rbx,%rbp,8)

    incq    %r15
    addq    %r14, %rbx
    cmpq    %r12, %r15
    jb      .Lrow_loop

    xorl    %eax, %eax
    jmp     .Lrestore

.Lnot_positive_definite:
    leaq    1(%r15), %rax

.Lrestore:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
