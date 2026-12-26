    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    xorq    %r8, %r8                # j = 0
    leaq    (,%rdi,8), %rdx         # row stride in bytes
    movq    %rsi, %r11              # pointer to row j
.Lj:
    cmpq    %rdi, %r8
    jge     .Ldone
    movsd   (%r11,%r8,8), %xmm0     # d = A[j][j]
    xorq    %r10, %r10
.Lk1:
    cmpq    %r8, %r10
    jge     .Lk1end
    movsd   (%r11,%r10,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %r10
    jmp     .Lk1
.Lk1end:
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0            # d vs 0
    jbe     .Lfail                  # not (d > 0), including NaN
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r11,%r8,8)
    leaq    (%r11,%rdx), %rcx       # pointer to row i = j+1
    leaq    1(%r8), %r9             # i = j+1
.Li:
    cmpq    %rdi, %r9
    jge     .Lnextj
    movsd   (%rcx,%r8,8), %xmm1     # s = A[i][j]
    xorq    %r10, %r10
.Lk2:
    cmpq    %r8, %r10
    jge     .Lk2end
    movsd   (%rcx,%r10,8), %xmm2
    mulsd   (%r11,%r10,8), %xmm2
    subsd   %xmm2, %xmm1
    incq    %r10
    jmp     .Lk2
.Lk2end:
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx,%r8,8)
    addq    %rdx, %rcx
    incq    %r9
    jmp     .Li
.Lnextj:
    addq    %rdx, %r11
    incq    %r8
    jmp     .Lj
.Lfail:
    leaq    1(%r8), %rax
    ret
.Ldone:
    xorl    %eax, %eax
    ret
    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
