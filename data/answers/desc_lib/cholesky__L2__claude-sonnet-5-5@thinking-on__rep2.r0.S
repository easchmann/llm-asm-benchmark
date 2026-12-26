    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    xorq    %r8, %r8                /* i */
    movq    %rsi, %rdx              /* pointer to row i */
.Li:
    cmpq    %rdi, %r8
    jge     .Ldone
    xorq    %r9, %r9                /* j */
    movq    %rsi, %rcx              /* pointer to row j */
.Lj:
    cmpq    %r8, %r9
    jg      .Lnexti
    movsd   (%rdx,%r9,8), %xmm0
    xorl    %eax, %eax              /* k */
.Lk:
    cmpq    %r9, %rax
    jge     .Lkdone
    movsd   (%rdx,%rax,8), %xmm1
    mulsd   (%rcx,%rax,8), %xmm1
    subsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Lk
.Lkdone:
    cmpq    %r8, %r9
    je      .Ldiag
    divsd   (%rcx,%r9,8), %xmm0
    movsd   %xmm0, (%rdx,%r9,8)
    jmp     .Lnextj
.Ldiag:
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfail                  /* s <= 0 or NaN */
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rdx,%r9,8)
.Lnextj:
    leaq    (%rcx,%rdi,8), %rcx
    incq    %r9
    jmp     .Lj
.Lnexti:
    leaq    (%rdx,%rdi,8), %rdx
    incq    %r8
    jmp     .Li
.Ldone:
    xorl    %eax, %eax
    ret
.Lfail:
    leaq    1(%r8), %rax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
