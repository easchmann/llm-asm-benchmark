    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    leaq    (,%rdi,8), %rdx        # row stride in bytes
    xorq    %r8, %r8               # i
    movq    %rsi, %r11             # pointer to row i
.Li:
    cmpq    %rdi, %r8
    jge     .Ldone
    xorq    %r9, %r9               # j
    movq    %rsi, %rcx             # pointer to row j
.Lj:
    movsd   (%r11,%r9,8), %xmm0
    xorq    %r10, %r10             # k
.Lk:
    cmpq    %r9, %r10
    jge     .Lkdone
    movsd   (%r11,%r10,8), %xmm1
    mulsd   (%rcx,%r10,8), %xmm1
    subsd   %xmm1, %xmm0
    incq    %r10
    jmp     .Lk
.Lkdone:
    cmpq    %r8, %r9
    jge     .Ldiag
    divsd   (%rcx,%r9,8), %xmm0
    movsd   %xmm0, (%r11,%r9,8)
    incq    %r9
    addq    %rdx, %rcx
    jmp     .Lj
.Ldiag:
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0           # compare s with 0
    jbe     .Lfail                 # s <= 0 or NaN
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r11,%r9,8)
    incq    %r8
    addq    %rdx, %r11
    jmp     .Li
.Lfail:
    leaq    1(%r8), %rax
    ret
.Ldone:
    xorl    %eax, %eax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
