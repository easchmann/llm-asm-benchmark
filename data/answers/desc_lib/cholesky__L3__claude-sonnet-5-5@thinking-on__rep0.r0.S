    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    xorl    %r8d, %r8d              # i = 0
    movq    %rsi, %rax              # rax = row i pointer
    leaq    (,%rdi,8), %r10         # row stride in bytes
.Li:
    cmpq    %rdi, %r8
    jae     .Ldone
    xorl    %r9d, %r9d              # j = 0
    movq    %rsi, %rdx              # rdx = row j pointer
.Lj:
    movsd   (%rax,%r9,8), %xmm0
    xorl    %ecx, %ecx              # k = 0
.Lk:
    cmpq    %r9, %rcx
    jae     .Lkend
    movsd   (%rax,%rcx,8), %xmm1
    mulsd   (%rdx,%rcx,8), %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk
.Lkend:
    cmpq    %r8, %r9
    jae     .Ldiag
    divsd   (%rdx,%r9,8), %xmm0
    movsd   %xmm0, (%rax,%r9,8)
    incq    %r9
    addq    %r10, %rdx
    jmp     .Lj
.Ldiag:
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0            # compare s with 0
    jbe     .Lfail                  # s <= 0 or NaN
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rax,%r8,8)
    addq    %r10, %rax
    incq    %r8
    jmp     .Li
.Lfail:
    leaq    1(%r8), %rax
    ret
.Ldone:
    xorl    %eax, %eax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
