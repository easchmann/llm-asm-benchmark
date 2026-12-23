    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    xorl    %r8d, %r8d              # j = 0
    movq    %rdi, %r11
    shlq    $3, %r11                # row stride in bytes
    movq    %rsi, %r9               # pointer to row j
.Lj:
    cmpq    %rdi, %r8
    jge     .Ldone
    movsd   (%r9,%r8,8), %xmm0      # d = A[j][j]
    xorl    %ecx, %ecx
.Lk1:
    cmpq    %r8, %rcx
    jge     .Lk1d
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk1
.Lk1d:
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0            # d > 0 ?
    jbe     .Lfail
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r9,%r8,8)
    leaq    (%r9,%r11), %r10        # row i = j+1
    leaq    1(%r8), %rax            # i = j+1
.Li:
    cmpq    %rdi, %rax
    jge     .Lnext
    movsd   (%r10,%r8,8), %xmm1     # s = A[i][j]
    xorl    %ecx, %ecx
.Lk2:
    cmpq    %r8, %rcx
    jge     .Lk2d
    movsd   (%r10,%rcx,8), %xmm2
    mulsd   (%r9,%rcx,8), %xmm2
    subsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Lk2
.Lk2d:
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%r8,8)
    addq    %r11, %r10
    incq    %rax
    jmp     .Li
.Lnext:
    addq    %r11, %r9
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
